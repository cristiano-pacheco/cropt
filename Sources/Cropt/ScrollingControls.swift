import AppKit
import CroptCore

/// Shows a frame around the area of a Scrolling Capture, and a panel with the preview and the
/// buttons beside it.
@MainActor
final class ScrollingControls: ScrollingControlsPresenting {
  private let layout = ScrollingControlsLayout()
  private var panels: [NSPanel] = []
  private var view: ScrollingControlsView?
  private var choice: ScrollingChoice?
  private var continuation: CheckedContinuation<ScrollingChoice, Never>?

  func open(around area: AreaSelection) {
    close()
    choice = nil
    guard let screen = NSScreen.screens.first(where: { $0.displayID == area.display.id }) else {
      // The display was just unplugged, so there is nothing to capture.
      return choose(.cancel)
    }
    // CroptCore measures from the top left of the display, and macOS from the bottom left.
    let rect = CGRect(
      x: screen.frame.minX + area.rect.minX, y: screen.frame.maxY - area.rect.maxY,
      width: area.rect.width, height: area.rect.height)

    let border = FloatingPanel(
      frame: rect.insetBy(dx: -AreaBorderView.thickness, dy: -AreaBorderView.thickness))
    border.title = "Scrolling Capture area"
    border.contentView = AreaBorderView()
    // Scrolling and clicks go to the app underneath.
    border.ignoresMouseEvents = true

    let controls = FloatingPanel(frame: layout.panelFrame(beside: rect, in: screen.visibleFrame))
    controls.title = "Scrolling Capture"
    controls.hasShadow = true
    let view = ScrollingControlsView(previewSize: layout.previewSize) { [weak self] in
      self?.choose($0)
    }
    controls.contentView = view

    self.view = view
    panels = [border, controls]
    for panel in panels { panel.orderFrontRegardless() }
  }

  func show(_ progress: ScrollingProgress) {
    view?.show(progress)
  }

  func userChoice() async -> ScrollingChoice {
    if let choice { return choice }
    return await withCheckedContinuation { continuation = $0 }
  }

  func close() {
    for panel in panels { panel.close() }
    panels = []
    view = nil
    choose(.cancel)
  }

  /// Only the first choice counts.
  private func choose(_ choice: ScrollingChoice) {
    guard self.choice == nil else { return }
    self.choice = choice
    continuation?.resume(returning: choice)
    continuation = nil
  }
}

/// A clear window above the others that never takes the keyboard, so the app in use stays in front.
private final class FloatingPanel: NSPanel {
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

  // The border of an area at the top of the display must not move below the menu bar.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

/// Draws a border just outside the area.
@MainActor
private final class AreaBorderView: NSView {
  static let thickness: CGFloat = 3

  override func draw(_ dirtyRect: NSRect) {
    let border = NSBezierPath(
      rect: bounds.insetBy(dx: Self.thickness / 2, dy: Self.thickness / 2))
    border.lineWidth = Self.thickness
    NSColor.systemBlue.setStroke()
    border.stroke()
  }
}
