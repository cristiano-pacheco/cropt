import AppKit
import CroptCore

/// The frame of the crop, and how the pointer and the keys work on it.
extension EditorCanvas {
  func drawCrop() {
    CropFrame(editing: editor, place: imageToView, area: area, view: self).draw()
  }

  func updateCropCursor(at point: CGPoint) {
    editor.setCropCursor(at: point, tolerance: toleranceInPixels)
  }

  /// Applies the crop when `event` is a double-click inside it. Returns whether it did.
  func applyCrop(with event: NSEvent) -> Bool {
    guard editor.isCropping, event.clickCount == 2,
      editor.content.crop.contains(imagePoint(at: location(of: event)))
    else { return false }
    editor.applyCrop()
    return true
  }

  /// Moves the crop or the selected Annotation when `event` is an arrow key: by 1 pixel, and with ⇧
  /// by 10. With ⌥, only the right and bottom edges of the crop move. Returns whether it was one.
  func nudge(with event: NSEvent) -> Bool {
    var distance: CGVector
    switch event.specialKey {
    case .leftArrow: distance = CGVector(dx: -1, dy: 0)
    case .rightArrow: distance = CGVector(dx: 1, dy: 0)
    case .upArrow: distance = CGVector(dx: 0, dy: -1)
    case .downArrow: distance = CGVector(dx: 0, dy: 1)
    default: return false
    }
    if event.modifierFlags.contains(.shift) {
      distance = CGVector(dx: distance.dx * 10, dy: distance.dy * 10)
    }
    if editor.isCropping {
      editor.nudgeCrop(
        by: distance, resizing: event.modifierFlags.contains(.option), at: event.timestamp)
    } else {
      editor.nudgeSelection(by: distance, at: event.timestamp)
    }
    return true
  }
}

extension DragModifiers {
  init(_ flags: NSEvent.ModifierFlags) {
    self = []
    if flags.contains(.shift) { insert(.shift) }
    if flags.contains(.option) { insert(.option) }
    if flags.contains(.command) { insert(.command) }
  }
}

extension BoxHandle {
  var cursorPosition: NSCursor.FrameResizePosition {
    switch self {
    case .topLeft: .topLeft
    case .top: .top
    case .topRight: .topRight
    case .right: .right
    case .bottomRight: .bottomRight
    case .bottom: .bottom
    case .bottomLeft: .bottomLeft
    case .left: .left
    }
  }
}
