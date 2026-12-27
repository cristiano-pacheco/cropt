import CoreGraphics

/// Moves, resizes or replaces the crop.
struct CropDrag: EditorDrag {
  private let press: EditorPress
  private let part: CropPart

  init(_ press: EditorPress) {
    self.press = press
    let crop = press.content.crop
    let part = CropPart(at: press.point, of: crop, tolerance: press.tolerance)
    // A crop of the whole image has nowhere to move, so the user is drawing the first one.
    let isWhole = crop.size == press.imageSize
    self.part = part == .inside && isWhole ? .outside : part
  }

  func content(at point: CGPoint) -> EditorContent {
    var content = press.content
    let geometry = CropGeometry(
      image: press.imageSize, ratio: content.cropRatio.value(for: press.imageSize))
    let distance = press.distance(to: point)
    guard distance != .zero else { return content }

    switch part {
    case .inside:
      content.crop = geometry.moving(content.crop, by: distance)
    case .handle(let handle):
      // Follows the distance, not the pointer itself, so the edge does not jump at the start.
      let position = handle.position(on: content.crop)
      let target = CGPoint(x: position.x + distance.dx, y: position.y + distance.dy)
      content.crop = geometry.resizing(content.crop, with: handle, to: target)
    case .outside:
      // A click with a shaky hand must not replace the crop.
      guard hypot(distance.dx, distance.dy) > press.tolerance else { return content }
      let start = CGPoint(
        x: min(max(press.point.x, 0), press.imageSize.width).rounded(),
        y: min(max(press.point.y, 0), press.imageSize.height).rounded())
      content.crop = geometry.resizing(
        CGRect(origin: start, size: .zero), with: .bottomRight, to: point)
    }
    return content
  }
}
