import AppKit
import CroptCore

/// Shows Quick Access: one small floating panel for each Thumbnail.
@MainActor
final class QuickAccessStack: QuickAccessPresenting {
  /// What the user can do with a Thumbnail. Set it before the first Capture.
  var handlers: ThumbnailHandlers?

  private let layout = QuickAccessLayout()
  private var thumbnails: [Thumbnail] = []
  private var displayID: Display.ID?
  private var panels: [Thumbnail.ID: ThumbnailPanel] = [:]

  init() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  func show(_ thumbnails: [Thumbnail], on display: Display) {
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
    guard let handlers, let area = screen?.visibleFrame else { return }

    for (thumbnail, frame) in zip(thumbnails, layout.frames(count: thumbnails.count, in: area)) {
      if let panel = panels[thumbnail.id] {
        panel.setFrame(frame, display: true)
      } else {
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
final class ThumbnailPanel: NSPanel {
  init(showing thumbnail: Thumbnail, in frame: CGRect, handlers: ThumbnailHandlers) {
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
    title = "Thumbnail"
    contentView = ThumbnailView(thumbnail: thumbnail, size: frame.size, handlers: handlers)
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}
