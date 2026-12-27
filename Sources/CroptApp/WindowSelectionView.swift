import AppKit
import CroptCore

/// Covers one display, highlights the part of the chosen window that is on it, and follows the
/// pointer. Points it gives and takes are measured from the top left corner of the main display.
@MainActor
final class WindowSelectionView: NSView {
  /// The frame of the window under the pointer, or `nil` when there is none.
  var highlighted: CGRect? {
    didSet { if highlighted != oldValue { needsDisplay = true } }
  }

  private let origin: CGPoint
  private let moved: (CGPoint) -> Void
  private let clicked: (CGPoint) -> Void
  private let cancelled: () -> Void

  init(
    display: PlacedDisplay, moved: @escaping (CGPoint) -> Void,
    clicked: @escaping (CGPoint) -> Void, cancelled: @escaping () -> Void
  ) {
    self.origin = display.origin
    self.moved = moved
    self.clicked = clicked
    self.cancelled = cancelled
    super.init(frame: CGRect(origin: .zero, size: display.display.size))
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .cursorUpdate],
        owner: self))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("WindowSelectionView is only created in code")
  }

  // CroptCore measures from the top left corner, so this view does too.
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  // Lets the first click count on a display that does not have the keyboard.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  // MARK: Input

  override func cursorUpdate(with event: NSEvent) {
    NSCursor.pointingHand.set()
  }

  override func mouseMoved(with event: NSEvent) {
    NSCursor.pointingHand.set()
    moved(location(of: event))
  }

  override func mouseDragged(with event: NSEvent) {
    moved(location(of: event))
  }

  // Not on the way down, or the app below would get the other half of the click.
  override func mouseUp(with event: NSEvent) {
    clicked(location(of: event))
  }

  /// macOS calls this for Escape.
  override func cancelOperation(_ sender: Any?) {
    cancelled()
  }

  override func keyDown(with event: NSEvent) {
    // Turns Escape into `cancelOperation`. Other keys do nothing, not even beep.
    interpretKeyEvents([event])
  }

  override func doCommand(by selector: Selector) {
    if selector == #selector(cancelOperation) { cancelOperation(nil) }
  }

  override func insertText(_ insertString: Any) {}

  private func location(of event: NSEvent) -> CGPoint {
    let point = convert(event.locationInWindow, from: nil)
    return CGPoint(x: point.x + origin.x, y: point.y + origin.y)
  }

  // MARK: Drawing

  override func draw(_ dirtyRect: NSRect) {
    let window = highlighted?.offsetBy(dx: -origin.x, dy: -origin.y)
    let shade = NSBezierPath(rect: bounds)
    if let window {
      shade.append(NSBezierPath(rect: window))
      shade.windingRule = .evenOdd
    }
    NSColor.black.withAlphaComponent(0.25).setFill()
    shade.fill()

    guard let window else { return }
    NSColor.systemBlue.withAlphaComponent(0.2).setFill()
    NSBezierPath(rect: window).fill()
    // Inside the window, so it also shows when the window fills the display.
    let border = NSBezierPath(rect: window.insetBy(dx: 1.5, dy: 1.5))
    border.lineWidth = 3
    NSColor.systemBlue.setStroke()
    border.stroke()
  }
}
