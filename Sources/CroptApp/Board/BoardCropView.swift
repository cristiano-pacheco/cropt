import AppKit
import CroptCore

/// All of the image that the user crops, over everything else on the Board. `CropFrame` goes on it.
///
/// It is drawn once and not for each step of a drag, because only the frame changes then.
final class BoardCropView: NSView {
  /// The crop on show, with its image as it was when the user started.
  private var shown: (crop: BoardCrop, content: EditorContent)?
  private var place = CGAffineTransform.identity

  override var isFlipped: Bool { true }
  // The canvas handles the pointer.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the image of `crop`, or nothing. `toView` is the way from the Board to this view.
  func show(_ crop: BoardCrop?, toView: CGAffineTransform) {
    isHidden = crop == nil
    let isNew = crop !== shown?.crop
    if isNew { shown = crop.map { ($0, $0.content) } }
    let place = crop?.toBoard.concatenating(toView) ?? .identity
    guard isNew || place != self.place else { return }
    self.place = place
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let shown, let context = NSGraphicsContext.current?.cgContext else { return }
    let renderer = shown.crop.renderer
    let area = renderer.imageBounds
    // White beneath transparent parts, as in the Export.
    context.setFillColor(BoardScene.paper)
    context.fill(area.applying(place))
    context.saveGState()
    context.concatenate(place)
    context.clip(to: area)
    renderer.draw(shown.content, showing: area, in: context)
    context.restoreGState()
  }
}

/// The pointer and the keys while the user crops.
extension BoardCanvas {
  /// The crop, the way from its pixels to this view, and how far the pointer may miss.
  private var cropping: (crop: BoardCrop, toView: CGAffineTransform, tolerance: CGFloat)? {
    board.crop.map {
      let toView = $0.toBoard.concatenating(board.viewport.transform)
      return ($0, toView, ImageEditing.pointerTolerance / toView.a)
    }
  }

  func drawCrop() {
    guard let cropping else { return }
    CropFrame(
      editing: cropping.crop, place: cropping.toView, area: cropping.crop.shownArea, view: self
    ).draw()
  }

  /// Starts a drag of the crop. A double-click inside applies it. Returns `false` when the user does
  /// not crop.
  func pressCrop(with event: NSEvent) -> Bool {
    guard let (crop, toView, tolerance) = cropping else { return false }
    let point = location(of: event).applying(toView.inverted())
    if event.clickCount == 2, crop.content.crop.contains(point) {
      crop.applyCrop()
    } else {
      _ = crop.press(at: point, tolerance: tolerance)
      updateCropCursor(at: location(of: event))
    }
    return true
  }

  /// Lets the crop follow the pointer at `point` of this view.
  func dragCrop(to point: CGPoint, with flags: NSEvent.ModifierFlags) -> Bool {
    guard let cropping else { return false }
    cropping.crop.drag(
      to: point.applying(cropping.toView.inverted()), with: DragModifiers(flags))
    return true
  }

  func updateCropCursor(at point: CGPoint) {
    guard let cropping else { return }
    cropping.crop.setCropCursor(
      at: point.applying(cropping.toView.inverted()), tolerance: cropping.tolerance)
  }
}
