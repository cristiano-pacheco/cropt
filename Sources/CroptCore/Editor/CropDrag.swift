import CoreGraphics

/// Moves, resizes or replaces the crop.
struct CropDrag: EditorDrag {
  private let press: EditorPress
  private let part: CropPart
  /// How far the pointer has to go, in pixels. A click with a shaky hand must not draw a crop.
  private let threshold: CGFloat

  init(_ press: EditorPress) {
    self.press = press
    let crop = press.content.crop
    part = CropPart(
      at: press.point, of: crop, isUntouched: press.isCropUntouched, point: press.pointLength)
    // A crop that the user made is worth more care than the first one.
    let isFirst = press.isCropUntouched && crop.contains(press.point)
    threshold = part == .outside ? (isFirst ? 3 : 8) * press.pointLength : 0
  }

  func content(at point: CGPoint) -> EditorContent { content(at: point, with: []) }

  func content(at point: CGPoint, with modifiers: DragModifiers) -> EditorContent {
    var content = press.content
    let distance = press.distance(to: point)
    guard hypot(distance.dx, distance.dy) > threshold else { return content }
    let ratio = content.cropRatio.value(for: press.imageSize)
    let keepsShape = modifiers.contains(.shift)

    switch part {
    case .inside:
      content.crop = CropGeometry(image: press.imageSize, ratio: ratio)
        .moving(content.crop, by: distance)
    case .handle(let handle):
      let present = keepsShape ? content.crop.width / content.crop.height : nil
      let geometry = CropGeometry(image: press.imageSize, ratio: ratio ?? present)
      // Follows the distance, not the pointer itself, so the edge does not jump at the start.
      let position = handle.position(on: content.crop)
      let target = CGPoint(x: position.x + distance.dx, y: position.y + distance.dy)
      content.crop = geometry.resizing(content.crop, with: handle, to: target)
    case .outside:
      let geometry = CropGeometry(image: press.imageSize, ratio: ratio ?? (keepsShape ? 1 : nil))
      let start = CGPoint(
        x: min(max(press.point.x, 0), press.imageSize.width).rounded(),
        y: min(max(press.point.y, 0), press.imageSize.height).rounded())
      content.crop = geometry.resizing(
        CGRect(origin: start, size: .zero), with: .bottomRight, to: point)
    }
    return content
  }
}
