import AppKit
import CroptCore

/// Shows Quick Access: one small floating panel for each Thumbnail.
@MainActor
final class QuickAccessStack: QuickAccessPresenting {
  /// What the user can do with a Thumbnail. Set it before the first Capture.
  var handlers: ThumbnailHandlers?

  private var layout = QuickAccessLayout()
  private var thumbnails: [Thumbnail] = []
  private var displayID: Display.ID?
  private var panels: [Thumbnail.ID: ThumbnailPanel] = [:]

  init() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  func show(_ thumbnails: [Thumbnail], on display: Display, layout: QuickAccessLayout) {
    self.layout = layout
    self.thumbnails = thumbnails
    displayID = display.id

    let shown = Set(thumbnails.map(\.id))
    for (id, panel) in panels where !shown.contains(id) {
      panel.close()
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

    for (thumbnail, frame) in zip(thumbnails, layout.frames(count: thumbnails.count, in: area)) {
      // A Thumbnail draws for one size, so another size needs a new one.
      if let panel = panels[thumbnail.id], panel.frame.size == frame.size {
        panel.show(thumbnail.buttons)
        panel.move(to: frame)
      } else {
        panels[thumbnail.id]?.close()
        let panel = ThumbnailPanel(showing: thumbnail, in: frame, handlers: handlers)
        panels[thumbnail.id] = panel
        panel.orderFrontRegardless()
      }
    }
  }

  @objc private func displaysChanged() {
    arrange()
  }
}

/// A floating window that never takes the keyboard, so the app in use stays in front.
private final class ThumbnailPanel: NSPanel {
  private let thumbnailView: ThumbnailView
  /// When the panel last moved, in seconds since the Mac started, as in `NSEvent.timestamp`.
  private var lastMove: TimeInterval?

  init(showing thumbnail: Thumbnail, in frame: CGRect, handlers: ThumbnailHandlers) {
    thumbnailView = ThumbnailView(thumbnail: thumbnail, size: frame.size, handlers: handlers)
    super.init(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    appearance = NSAppearance(named: .aqua)
    isReleasedWhenClosed = false
    // The view draws the rounded card.
    backgroundColor = .clear
    isOpaque = false
    hasShadow = true
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    hidesOnDeactivate = false
    animationBehavior = .none
    // Cropt is almost never the app in front, and the buttons are explained only by their tooltips.
    allowsToolTipsWhenApplicationIsInactive = true
    title = "Thumbnail"
    contentView = thumbnailView
  }

  func show(_ buttons: [ThumbnailButton]) {
    thumbnailView.show(buttons)
  }

  func move(to frame: CGRect) {
    guard frame != self.frame else { return }
    setFrame(frame, display: true)
    lastMove = ProcessInfo.processInfo.systemUptime
  }

  override func sendEvent(_ event: NSEvent) {
    // Closing a Thumbnail moves the next one under the pointer. Without this, a double click on
    // Close would discard a second Capture, and there is no way to get it back.
    if event.type == .leftMouseDown, let lastMove,
      event.timestamp - lastMove < NSEvent.doubleClickInterval
    {
      return
    }
    super.sendEvent(event)
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}
