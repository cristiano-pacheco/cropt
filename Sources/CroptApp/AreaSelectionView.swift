import AppKit
import CroptCore
import OSLog

/// Covers one display, draws the area and its dimensions, and follows the pointer.
@MainActor
final class AreaSelectionView: NSView {
  private static let log = Logger(category: "Magnifier")

  private let display: Display
  /// Called with the chosen area, or with `nil` when the user cancels.
  private let finish: (AreaSelection?) -> Void
  private var drag: AreaDrag? {
    didSet { hint?.isHidden = drag != nil }
  }
  private let hint: OverlayLabelView?
  private let shade = SelectionShade()
  /// Two lines outside the area, so nothing covers what will be captured.
  private let edges = [DesignColor.selectionShadow, .surface].map { color in
    let edge = CALayer()
    edge.borderColor = color.nsColor.cgColor
    edge.borderWidth = 1
    return edge
  }
  private let dimensions = OverlayLabelView()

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
    hint = aids.hint.map(OverlayLabelView.init)
    magnifier = Magnifier(on: display)
    magnifierView = aids.showsMagnifier ? MagnifierView() : nil
    super.init(frame: CGRect(origin: .zero, size: display.size))
    wantsLayer = true
    // Before the views, so it lies beneath them.
    for layer in [shade.root] + edges { self.layer?.addSublayer(layer) }
    addSubview(dimensions)
    showSelection()
    if let hint {
      hint.setFrameOrigin(
        CGPoint(
          x: (display.size.width - hint.frame.width) / 2, y: (display.size.height * 0.75).rounded())
      )
      addSubview(hint)
    }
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

  // Keeps AppKit from making a picture as large as the display. See `SelectionShade`.
  override var wantsUpdateLayer: Bool { true }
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
    drag?.keepsSquare = event.modifierFlags.contains(.shift)
    movePointer(to: location(of: event))
    showSelection()
  }

  override func mouseDragged(with event: NSEvent) {
    drag?.keepsSquare = event.modifierFlags.contains(.shift)
    drag?.move(to: location(of: event))
    movePointer(to: location(of: event))
    showSelection()
  }

  override func mouseUp(with event: NSEvent) {
    drag?.move(to: location(of: event))
    let selection = drag?.selection
    drag = nil
    let end = location(of: event)
    movePointer(to: bounds.contains(end) ? end : nil)
    showSelection()
    // A click without a drag chooses nothing, so the user can try again.
    if let selection { finish(selection) }
  }

  /// macOS calls this for Escape.
  override func cancelOperation(_ sender: Any?) {
    finish(nil)
  }

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      drag?.movesArea = true
      return
    }
    // Turns Escape into `cancelOperation`. Other keys do nothing, not even beep.
    interpretKeyEvents([event])
  }

  override func keyUp(with event: NSEvent) {
    guard event.charactersIgnoringModifiers == " " else { return }
    drag?.movesArea = false
  }

  /// ⇧ counts at once, also while the pointer rests.
  override func flagsChanged(with event: NSEvent) {
    guard drag != nil else { return }
    drag?.keepsSquare = event.modifierFlags.contains(.shift)
    showSelection()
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

  // MARK: Showing the area

  private func showSelection() {
    let selection = drag?.selection
    CATransaction.withoutAnimation {
      shade.show(around: selection?.rect, in: bounds)
      for (distance, edge) in zip([CGFloat(2), 1], edges) {
        edge.isHidden = selection == nil
        if let area = selection?.rect { edge.frame = area.insetBy(dx: -distance, dy: -distance) }
      }
    }
    dimensions.isHidden = selection == nil
    if let selection {
      dimensions.show(selection.dimensions, beside: selection.rect, within: bounds)
    }
  }
}
