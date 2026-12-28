import AppKit

/// A clear window above the others that never takes the keyboard, so the app in use stays in front.
///
/// Its view draws what is visible, such as a card with round corners.
class FloatingPanel: NSPanel {
  /// Whether macOS leaves the panel where it is when it covers the menu bar.
  var canCoverMenuBar = false

  init(frame: CGRect) {
    super.init(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    setFrame(frame, display: false)
    appearance = NSAppearance(named: .aqua)
    isReleasedWhenClosed = false
    backgroundColor = .clear
    isOpaque = false
    hasShadow = false
    level = .statusBar
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    hidesOnDeactivate = false
    animationBehavior = .none
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    canCoverMenuBar ? frameRect : super.constrainFrameRect(frameRect, to: screen)
  }
}
