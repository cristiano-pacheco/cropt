import AppKit
import CroptCore
import OSLog

/// Covers one display, draws the area and its dimensions, and follows the pointer.
@MainActor
final class AreaSelectionView: NSView {
  private static let log = Logger(
    subsystem: "io.github.cristiano-pacheco.cropt", category: "Magnifier")

  private let display: Display
  /// Called with the chosen area, or with `nil` when the user cancels.
  private let finish: (AreaSelection?) -> Void
  private var drag: AreaDrag?

  private let crosshair: [CrosshairLineView]
  private let magnifier: Magnifier
  private let magnifierView: MagnifierView?
  /// Brings the images that the magnifier enlarges.
  private var magnifying: Task<Void, Never>?
  private var displayImage: CGImage?
  /// Where the pointer is, or `nil` while it is on another display.
  private var pointer: CGPoint?

  init(display: Display, aids: SelectionAids, finish: @escaping (AreaSelection?) -> Void) {
    self.display = display
    self.finish = finish
    crosshair =
      aids.showsCrosshair
      ? [true, false].map { CrosshairLineView(isVertical: $0, size: display.size) } : []
    magnifier = Magnifier(on: display)
    magnifierView = aids.showsMagnifier ? MagnifierView() : nil
    super.init(frame: CGRect(origin: .zero, size: display.size))
    for view in crosshair { addSubview(view) }
    if let magnifierView {
      addSubview(magnifierView)
      let images = aids.magnifierImages(of: display)
      magnifying = Task { [weak self] in
        do {
          for try await image in images {
            // One may still arrive after `close`.
            guard !Task.isCancelled else { return }
            self?.magnify(image)
          }
        } catch {
          // The user can still select without the magnifier, and a message now would close the
          // selection. If the screen cannot be captured at all, the capture that follows says so.
          Self.log.error("The magnifier stopped: \(error)")
          self?.magnify(nil)
        }
      }
    }
    addTrackingArea(
      NSTrackingArea(
        rect: .zero,
        options: [
          .activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate,
        ],
        owner: self))
  }

  /// Stops and lets go of the images of the screen now. macOS may keep a closed window for a while.
  func close() {
    magnifying?.cancel()
    magnifying = nil
    magnify(nil)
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
    movePointer(to: location(of: event))
  }

  override func mouseExited(with event: NSEvent) {
    // During a drag, the area still follows the pointer along the edge of this display.
    if drag == nil { movePointer(to: nil) }
  }

  override func mouseDown(with event: NSEvent) {
    drag = AreaDrag(on: display, from: location(of: event))
    movePointer(to: location(of: event))
    needsDisplay = true
  }

  override func mouseDragged(with event: NSEvent) {
    drag?.move(to: location(of: event))
    movePointer(to: location(of: event))
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    drag?.move(to: location(of: event))
    let selection = drag?.selection
    drag = nil
    let end = location(of: event)
    movePointer(to: bounds.contains(end) ? end : nil)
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

  // MARK: Crosshair and magnifier

  /// Moves the crosshair and the magnifier to `point`, or hides them when it is `nil`.
  func movePointer(to point: CGPoint?) {
    pointer = point
    let corner = point.map(display.pixelCorner)
    for line in crosshair { line.move(to: corner) }
    updateMagnifier()
  }

  private func magnify(_ image: CGImage?) {
    displayImage = image
    updateMagnifier()
  }

  private func updateMagnifier() {
    guard let magnifierView else { return }
    guard let displayImage, let corner = pointer.map(display.pixelCorner) else {
      magnifierView.pixels = nil
      return
    }
    magnifierView.frame = magnifier.frame(at: corner, selecting: drag?.selection?.rect)
    magnifierView.pixels = magnifier.image(around: corner, in: displayImage)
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
