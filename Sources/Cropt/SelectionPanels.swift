import AppKit
import CroptCore

/// Covers every display with a panel and waits for the user to choose something. The area selection
/// and the window selection both use it.
@MainActor
final class SelectionPanels<Selection: Sendable> {
  private var panels: [SelectionPanel] = []
  private var continuation: CheckedContinuation<Selection?, Never>?

  init() {
    // What was chosen before the displays changed could be somewhere else now, so start over.
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.finish(nil) }
    }
  }

  /// Opens the panels and returns what `finish` gets. `fill` puts a view in the panel of one screen,
  /// or returns `false` to leave that screen out.
  func choose(
    with cursor: NSCursor, fill: (SelectionPanel, NSScreen) -> Bool
  ) async -> Selection? {
    finish(nil)
    return await withCheckedContinuation { continuation in
      self.continuation = continuation
      for screen in NSScreen.screens {
        let panel = SelectionPanel(covering: screen)
        guard fill(panel, screen) else { continue }
        panel.keyboardLost = { [weak self] in
          // Wait for macOS to finish moving the keyboard, perhaps to the panel of another display.
          Task { self?.keepKeyboard() }
        }
        panel.orderFrontRegardless()
        panels.append(panel)
      }
      guard !panels.isEmpty else { return finish(nil) }

      keepKeyboard()
      cursor.set()
    }
  }

  /// Closes the panels. `selection` is `nil` when the user cancels.
  func finish(_ selection: Selection?) {
    guard let continuation else { return }
    self.continuation = nil
    let closing = panels
    panels = []
    for panel in closing { panel.orderOut(nil) }
    NSCursor.arrow.set()
    continuation.resume(returning: selection)
  }

  /// Makes sure one panel has the keyboard, so Escape always cancels, even after the user switches
  /// to another app during the selection.
  private func keepKeyboard() {
    guard !panels.contains(where: \.isKeyWindow) else { return }
    let pointer = NSEvent.mouseLocation
    let underPointer = panels.first { NSMouseInRect(pointer, $0.frame, false) }
    (underPointer ?? panels.first)?.makeKey()
  }
}

/// A clear window over a whole display that takes the keyboard without activating Cropt, so the
/// app in front does not change while the user selects.
final class SelectionPanel: NSPanel {
  /// Called when another window takes the keyboard.
  var keyboardLost: (() -> Void)?

  init(covering screen: NSScreen) {
    super.init(
      contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    setFrame(screen.frame, display: false)
    appearance = NSAppearance(named: .aqua)
    isReleasedWhenClosed = false
    backgroundColor = .clear
    isOpaque = false
    hasShadow = false
    level = .screenSaver
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    hidesOnDeactivate = false
    ignoresMouseEvents = false
    animationBehavior = .none
  }

  /// Fills the panel with `view`, which gets the keyboard, over `background`.
  func show(_ view: NSView, over background: NSView? = nil) {
    let content = NSView(frame: view.frame)
    if let background { content.addSubview(background) }
    content.addSubview(view)
    contentView = content
    makeFirstResponder(view)
  }

  override var canBecomeKey: Bool { true }

  override func resignKey() {
    super.resignKey()
    keyboardLost?()
  }

  // Keeps macOS from moving the panel below the menu bar.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}
