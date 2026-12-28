import AppKit
import CroptCore

/// The frame of the crop, and how the pointer looks on it.
extension EditorCanvas {
  func drawCrop() {
    let crop = viewRect(of: editor.content.crop)
    let shade = NSBezierPath(rect: viewRect(of: area))
    shade.append(NSBezierPath(rect: crop))
    shade.windingRule = .evenOdd
    NSColor.black.withAlphaComponent(0.5).setFill()
    shade.fill()

    drawFrame(crop)
    for handle in BoxHandle.allCases {
      drawHandle(at: handle.position(on: editor.content.crop))
    }
  }

  func updateCropCursor(at point: CGPoint) {
    switch editor.cropPart(at: point, tolerance: toleranceInPixels) {
    case .handle(let handle):
      NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
    case .inside where editor.content.crop != area:
      NSCursor.openHand.set()
    case .inside, .outside:
      NSCursor.crosshair.set()
    }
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
