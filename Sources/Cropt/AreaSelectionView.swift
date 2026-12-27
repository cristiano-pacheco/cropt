import AppKit
import CroptCore

/// Covers one display, draws the area and its dimensions, and follows the pointer.
@MainActor
final class AreaSelectionView: NSView {
  private let display: Display
  /// Called with the chosen area, or with `nil` when the user cancels.
  private let finish: (AreaSelection?) -> Void
  private var drag: AreaDrag?

  init(display: Display, finish: @escaping (AreaSelection?) -> Void) {
    self.display = display
    self.finish = finish
    super.init(frame: CGRect(origin: .zero, size: display.size))
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .cursorUpdate],
        owner: self))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("AreaSelectionView is only created in code")
  }

  // CroptCore measures from the top left corner, so this view does too.
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  // Lets the drag start on a display that does not have the keyboard.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  // MARK: Input

  override func cursorUpdate(with event: NSEvent) {
    NSCursor.crosshair.set()
  }

  override func mouseMoved(with event: NSEvent) {
    NSCursor.crosshair.set()
  }

  override func mouseDown(with event: NSEvent) {
    drag = AreaDrag(on: display, from: location(of: event))
    needsDisplay = true
  }

  override func mouseDragged(with event: NSEvent) {
    drag?.move(to: location(of: event))
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    drag?.move(to: location(of: event))
    let selection = drag?.selection
    drag = nil
    needsDisplay = true
    // A click without a drag chooses nothing, so the user can try again.
    if let selection { finish(selection) }
  }

  /// macOS calls this for Escape.
  override func cancelOperation(_ sender: Any?) {
    finish(nil)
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
    convert(event.locationInWindow, from: nil)
  }

  // MARK: Drawing

  override func draw(_ dirtyRect: NSRect) {
    let shade = NSBezierPath(rect: bounds)
    if let area = drag?.selection?.rect {
      shade.append(NSBezierPath(rect: area))
      shade.windingRule = .evenOdd
    }
    NSColor.black.withAlphaComponent(0.25).setFill()
    shade.fill()

    guard let selection = drag?.selection else { return }
    let border = NSBezierPath(rect: selection.rect.insetBy(dx: -0.5, dy: -0.5))
    NSColor.white.setStroke()
    border.stroke()
    drawDimensions(of: selection)
  }

  private func drawDimensions(of selection: AreaSelection) {
    let text = NSAttributedString(
      string: selection.dimensions,
      attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
        .foregroundColor: NSColor.black,
      ])
    let textSize = text.size()
    let size = CGSize(width: ceil(textSize.width) + 12, height: ceil(textSize.height) + 6)
    let gap: CGFloat = 6

    // Below the area, or inside it when the area reaches the bottom of the display.
    var origin = CGPoint(x: selection.rect.maxX - size.width, y: selection.rect.maxY + gap)
    if origin.y + size.height > bounds.maxY {
      origin.y = selection.rect.maxY - size.height - gap
    }
    origin.x = min(max(origin.x, gap), bounds.maxX - size.width - gap)
    origin.y = min(max(origin.y, gap), bounds.maxY - size.height - gap)

    let label = CGRect(origin: origin, size: size)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: label, xRadius: 4, yRadius: 4).fill()
    text.draw(at: CGPoint(x: label.minX + 6, y: label.minY + 3))
  }
}
