import CoreGraphics

/// Moves, resizes or replaces the crop.
struct CropDrag: EditorDrag {
  private let press: EditorPress
  private let part: CropPart
  /// How far the pointer has to go, in pixels. A click with a shaky hand must not draw a crop.
  private let threshold: CGFloat
  /// Where the crop caught hold of the image in the last step.
  private(set) var snap = CropSnap()

  init(_ press: EditorPress) {
    self.press = press
    let crop = press.content.crop
    part = CropPart(
      at: press.point, of: crop, isUntouched: press.isCropUntouched, point: press.pointLength)
    // A crop that the user made is worth more care than the first one.
    let isFirst = press.isCropUntouched && crop.contains(press.point)
    threshold = part == .outside ? (isFirst ? 3 : 8) * press.pointLength : 0
  }

  mutating func content(at point: CGPoint) -> EditorContent { content(at: point, with: []) }

  mutating func content(at point: CGPoint, with modifiers: DragModifiers) -> EditorContent {
    snap = CropSnap()
    var content = press.content
    let distance = press.distance(to: point)
    guard hypot(distance.dx, distance.dy) > threshold else { return content }
    let ratio = content.cropRatio.value(for: press.imageSize)
    let keepsShape = modifiers.contains(.shift)
    let snapping =
      modifiers.contains(.command)
      ? nil : CropSnapping(levels: press.levels, pointLength: press.pointLength)

    switch part {
    case .inside:
      let geometry = CropGeometry(image: press.imageSize, ratio: ratio)
      let moved = snapping?.moving(content.crop, by: distance, in: geometry)
      content.crop = moved?.crop ?? geometry.moving(content.crop, by: distance)
      snap = moved?.snap ?? snap
    case .handle(let handle):
      let present = keepsShape ? content.crop.width / content.crop.height : nil
      // Follows the distance, not the pointer itself, so the edge does not jump at the start.
      let position = handle.position(on: content.crop)
      content.crop = resized(
        content.crop, with: handle,
        to: CGPoint(x: position.x + distance.dx, y: position.y + distance.dy),
        in: CropGeometry(image: press.imageSize, ratio: ratio ?? present), snapping)
    case .outside:
      let start = CGPoint(
        x: min(max(press.point.x, 0), press.imageSize.width).rounded(),
        y: min(max(press.point.y, 0), press.imageSize.height).rounded())
      content.crop = resized(
        CGRect(origin: start, size: .zero), with: .bottomRight, to: point,
        in: CropGeometry(image: press.imageSize, ratio: ratio ?? (keepsShape ? 1 : nil)), snapping)
    }
    return content
  }

  private mutating func resized(
    _ crop: CGRect, with handle: BoxHandle, to point: CGPoint, in geometry: CropGeometry,
    _ snapping: CropSnapping?
  ) -> CGRect {
    guard let snapping else { return geometry.resizing(crop, with: handle, to: point) }
    let resized = snapping.resizing(crop, with: handle, to: point, in: geometry)
    snap = resized.snap
    return resized.crop
  }
}
