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
        if let panel = old as? ReceiptPanel, panel.frame.size == frame.size {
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

/// A floating window that never takes the keyboard, so the app in use stays in front.
private class QuickAccessPanel: FloatingPanel {
  /// When the panel last moved, in seconds since the Mac started, as in `NSEvent.timestamp`.
  private var lastMove: TimeInterval?

  init(content: NSView, in frame: CGRect, title: String) {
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

  /// Fades in, also over the panel it replaces.
  func appear(isReplacing: Bool) {
    alphaValue = 0
    orderFrontRegardless()
    animate(isReplacing ? .thumbnailToReceipt : .thumbnailAppears) { $0.alphaValue = 1 }
  }

  /// Fades out and closes. It takes no clicks meanwhile.
  func leave() {
    // It is gone for the user and for VoiceOver already.
    title = ""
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
      return
    }
    animate(motion) { $0.setFrame(frame, display: true) }
  }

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
    // Close would close a second one.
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
}

private final class ReceiptPanel: QuickAccessPanel {
  private let receiptView: ReceiptView

  init(showing receipt: Receipt, in frame: CGRect, handlers: ThumbnailHandlers) {
    receiptView = ReceiptView(receipt, size: frame.size, handlers: handlers)
    super.init(content: receiptView, in: frame, title: "Receipt")
  }

  override func appear(isReplacing: Bool) {
    super.appear(isReplacing: isReplacing)
    receiptView.lookForPointer()
    receiptView.announce()
  }
}
