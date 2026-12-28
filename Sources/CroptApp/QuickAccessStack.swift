import AppKit
import CroptCore

/// Shows Quick Access: one small floating panel for each Thumbnail and each Receipt.
@MainActor
final class QuickAccessStack: QuickAccessPresenting {
  /// What the user can do with a Thumbnail. Set it before the first Capture.
  var handlers: ThumbnailHandlers?

  private var layout = QuickAccessLayout()
  private var items: [QuickAccessItem] = []
  private var displayID: Display.ID?
  private var panels: [Thumbnail.ID: QuickAccessPanel] = [:]

  init() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  func show(_ items: [QuickAccessItem], on display: Display, layout: QuickAccessLayout) {
    self.layout = layout
    self.items = items
    displayID = display.id

    let shown = Set(items.map(\.id))
    for (id, panel) in panels where !shown.contains(id) {
      panel.leave()
      panels[id] = nil
    }
    arrange()
  }

  private func arrange() {
    // The display may have been unplugged since the Capture.
    let screen = NSScreen.screens.first { $0.displayID == displayID } ?? NSScreen.main
    guard let handlers else {
      // Stops debug builds only: `AppDelegate` sets the handlers before anything can be captured.
      assertionFailure("Quick Access has no handlers")
      return
    }
    // Without any display there is nowhere to draw. `displaysChanged` tries again.
    guard let area = screen?.visibleFrame else { return }

    for (item, place) in zip(items, layout.frames(count: items.count, in: area)) {
      let old = panels[item.id]
      switch item {
      case .thumbnail(let thumbnail):
        // A Thumbnail draws for one size, so another size needs a new one.
        if let panel = old as? ThumbnailPanel, panel.frame.size == place.size {
          panel.show(thumbnail)
          panel.move(to: place)
        } else {
          open(ThumbnailPanel(showing: thumbnail, in: place, handlers: handlers), as: item.id)
        }
      case .receipt(let receipt):
        let frame = layout.receiptFrame(in: place)
        if let panel = old as? ReceiptPanel, panel.receipt == receipt,
          panel.frame.size == frame.size
        {
          panel.move(to: frame)
        } else {
          open(ReceiptPanel(showing: receipt, in: frame, handlers: handlers), as: item.id)
        }
      }
    }
  }

  /// Opens `panel` in the place of the one before, if any.
  private func open(_ panel: QuickAccessPanel, as id: Thumbnail.ID) {
    let old = panels.updateValue(panel, forKey: id)
    panel.appear(isReplacing: old != nil)
    old?.leave()
  }

  @objc private func displaysChanged() {
    arrange()
  }
}

/// A view that looks or acts differently under the pointer.
@MainActor
protocol PointerFollowing: NSView {
  var isUnderPointer: Bool { get set }
}

/// A floating window that never takes the keyboard, so the app in use stays in front.
private class QuickAccessPanel: FloatingPanel {
  /// When the panel appeared or last moved, in seconds since the Mac started, as in `NSEvent.timestamp`.
  private var lastMove: TimeInterval?

  private let content: any PointerFollowing

  init(content: any PointerFollowing, in frame: CGRect, title: String) {
    self.content = content
    super.init(frame: frame)
    hasShadow = true
    level = .floating
    // It stays when macOS sweeps the windows aside to show the desktop, and with Hide Others.
    collectionBehavior.insert(.stationary)
    canHide = false
    // Cropt is almost never the app in front, and icons are explained only by their tooltips.
    allowsToolTipsWhenApplicationIsInactive = true
    self.title = title
    contentView = content
  }

  /// Fades in, also over the panel it replaces. A new one also travels a little.
  func appear(isReplacing: Bool) {
    let place = frame
    let motion = isReplacing ? Motion.thumbnailToReceipt : .thumbnailAppears
    lastMove = ProcessInfo.processInfo.systemUptime
    alphaValue = 0
    if motion.following(.current).moves {
      setFrame(place.offsetBy(dx: 0, dy: -Motion.thumbnailTravel), display: false)
      destination = place
    }
    orderFrontRegardless()
    animate(motion) {
      $0.alphaValue = 1
      if destination != nil { $0.setFrame(place, display: true) }
    } whenDone: {
      self.followPointer()
    }
  }

  /// macOS tells a view about the pointer only when the pointer moves, not when the view does.
  private func followPointer() {
    guard isVisible, !isLeaving else { return }
    content.isUnderPointer = frame.contains(NSEvent.mouseLocation)
  }

  /// Fades out and closes. It takes no clicks meanwhile.
  func leave() {
    // It is gone for the user and for VoiceOver already.
    title = ""
    isLeaving = true
    ignoresMouseEvents = true
    animate(.thumbnailToReceipt) {
      $0.alphaValue = 0
    } whenDone: {
      self.close()
    }
  }

  func move(to frame: CGRect) {
    guard frame != self.frame, frame != destination else { return }
    destination = frame
    lastMove = ProcessInfo.processInfo.systemUptime
    let motion = Motion.stackClosesGap.following(.current)
    guard motion.moves else {
      setFrame(frame, display: true)
      followPointer()
      return
    }
    animate(motion) {
      $0.setFrame(frame, display: true)
    } whenDone: {
      self.followPointer()
    }
  }

  private var isLeaving = false
  /// Where the panel is on its way to.
  private var destination: CGRect?

  private func animate(
    _ motion: Motion, _ change: (QuickAccessPanel) -> Void,
    whenDone: (@MainActor () -> Void)? = nil
  ) {
    let motion = motion.following(.current)
    NSAnimationContext.runAnimationGroup { context in
      context.duration = motion.duration
      context.timingFunction = CAMediaTimingFunction(name: motion.timing)
      change(animator())
    } completionHandler: {
      MainActor.assumeIsolated { whenDone?() }
    }
  }

  override func sendEvent(_ event: NSEvent) {
    // A Thumbnail that leaves moves the next one under the pointer. Without this, a double click on
    // Close would close a second one. A new one can also appear where the user is about to click.
    if event.type == .leftMouseDown, let lastMove,
      event.timestamp - lastMove < NSEvent.doubleClickInterval
    {
      return
    }
    super.sendEvent(event)
  }
}

private final class ThumbnailPanel: QuickAccessPanel {
  private let thumbnailView: ThumbnailView

  init(showing thumbnail: Thumbnail, in frame: CGRect, handlers: ThumbnailHandlers) {
    thumbnailView = ThumbnailView(thumbnail: thumbnail, size: frame.size, handlers: handlers)
    super.init(content: thumbnailView, in: frame, title: "Thumbnail")
  }

  func show(_ thumbnail: Thumbnail) {
    thumbnailView.show(thumbnail)
  }

  override func sendEvent(_ event: NSEvent) {
    // Here, because the picture and the buttons do not pass on what they have no menu for.
    let opensMenu =
      event.type == .rightMouseDown
      || event.type == .leftMouseDown && event.modifierFlags.contains(.control)
    guard opensMenu else { return super.sendEvent(event) }
    NSMenu.popUpContextMenu(thumbnailView.makeMenu(), with: event, for: thumbnailView)
  }
}

private final class ReceiptPanel: QuickAccessPanel {
  let receipt: Receipt
  private let receiptView: ReceiptView

  init(showing receipt: Receipt, in frame: CGRect, handlers: ThumbnailHandlers) {
    self.receipt = receipt
    receiptView = ReceiptView(receipt, size: frame.size, handlers: handlers)
    super.init(content: receiptView, in: frame, title: "Receipt")
  }

  override func appear(isReplacing: Bool) {
    super.appear(isReplacing: isReplacing)
    receiptView.announce()
  }
}
