import AppKit
import CroptCore

/// The frame of the crop, and how the pointer and the keys work on it.
extension EditorCanvas {
  func drawCrop() {
    // On whole pixels of the display, or thin lines would look soft.
    let crop = backingAlignedRect(
      viewRect(of: editor.content.crop), options: .alignAllEdgesNearest)
    let shade = NSBezierPath(rect: viewRect(of: area))
    shade.append(NSBezierPath(rect: crop))
    shade.windingRule = .evenOdd
    NSColor.black.withAlphaComponent(0.5).setFill()
    shade.fill()

    if editor.isDragging { drawThirds(of: crop) }
    drawCropHandles(around: crop)
    drawSnapLines()
    if editor.isDragging { drawSize(beside: crop) }
  }

  private func drawThirds(of crop: CGRect) {
    let thickness: CGFloat = 1
    for part in [1.0 / 3, 2.0 / 3] as [CGFloat] {
      let column = CGRect(
        x: crop.minX + crop.width * part - thickness / 2, y: crop.minY, width: thickness,
        height: crop.height)
      let row = CGRect(
        x: crop.minX, y: crop.minY + crop.height * part - thickness / 2, width: crop.width,
        height: thickness)
      for (line, dx, dy) in [(column, -0.5, 0), (row, 0, -0.5)] as [(CGRect, CGFloat, CGFloat)] {
        let line = backingAlignedRect(line, options: .alignAllEdgesNearest)
        NSColor.black.withAlphaComponent(0.18).setFill()
        line.insetBy(dx: dx, dy: dy).intersection(crop).fill(using: .sourceOver)
        NSColor.white.withAlphaComponent(0.75).setFill()
        line.fill(using: .sourceOver)
      }
    }
  }

  /// Shows what the crop caught hold of, across the whole image.
  private func drawSnapLines() {
    let snap = editor.cropSnap
    let image = viewRect(of: area)
    DesignColor.accent.nsColor.setFill()
    if let x = snap.x {
      let place = viewPoint(of: CGPoint(x: x, y: 0)).x
      let line = CGRect(x: place - 0.5, y: image.minY, width: 1, height: image.height)
      backingAlignedRect(line, options: .alignAllEdgesNearest).fill()
    }
    if let y = snap.y {
      let place = viewPoint(of: CGPoint(x: 0, y: y)).y
      let line = CGRect(x: image.minX, y: place - 0.5, width: image.width, height: 1)
      backingAlignedRect(line, options: .alignAllEdgesNearest).fill()
    }
  }

  /// A thin line with thick corners and a bar on each side. All of it lies outside the crop, so
  /// nothing covers what will be kept.
  private func drawCropHandles(around crop: CGRect) {
    let line = NSBezierPath(rect: crop.insetBy(dx: -0.5, dy: -0.5))
    line.lineWidth = 1
    NSColor.white.setStroke()
    line.stroke()

    let thickness: CGFloat = 4
    let box = crop.insetBy(dx: -thickness / 2, dy: -thickness / 2)
    let across = CropPart.cornerLength(on: crop.width)
    let down = CropPart.cornerLength(on: crop.height)
    let marks = NSBezierPath()
    for (corner, dx, dy) in [
      (CGPoint(x: box.minX, y: box.minY), 1, 1), (CGPoint(x: box.maxX, y: box.minY), -1, 1),
      (CGPoint(x: box.maxX, y: box.maxY), -1, -1), (CGPoint(x: box.minX, y: box.maxY), 1, -1),
    ] as [(CGPoint, CGFloat, CGFloat)] {
      marks.move(to: CGPoint(x: corner.x + dx * across, y: corner.y))
      marks.line(to: corner)
      marks.line(to: CGPoint(x: corner.x, y: corner.y + dy * down))
    }
    let bar: CGFloat = 26
    let smallestSide: CGFloat = 70
    if crop.width >= smallestSide {
      for y in [box.minY, box.maxY] {
        marks.move(to: CGPoint(x: box.midX - bar / 2, y: y))
        marks.line(to: CGPoint(x: box.midX + bar / 2, y: y))
      }
    }
    if crop.height >= smallestSide {
      for x in [box.minX, box.maxX] {
        marks.move(to: CGPoint(x: x, y: box.midY - bar / 2))
        marks.line(to: CGPoint(x: x, y: box.midY + bar / 2))
      }
    }
    marks.lineCapStyle = .round
    marks.lineJoinStyle = .round
    marks.lineWidth = thickness + 1.5
    NSColor.black.withAlphaComponent(0.45).setStroke()
    marks.stroke()
    marks.lineWidth = thickness
    NSColor.white.setStroke()
    marks.stroke()
  }

  /// The size of the crop below its bottom right corner, or inside it when there is no room.
  private func drawSize(beside crop: CGRect) {
    let size = editor.content.crop.size
    let text = NSAttributedString(
      string: "\(Int(size.width)) × \(Int(size.height))",
      attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
        .foregroundColor: DesignColor.text.nsColor,
      ])
    let textSize = text.size()
    let gap: CGFloat = 12
    var pill = CGRect(
      x: crop.maxX, y: crop.maxY + gap, width: ceil(textSize.width) + 2 * gap, height: 24)
    pill.origin.x -= pill.width
    let room = visibleRect.insetBy(dx: 4, dy: 4)
    if pill.maxY > room.maxY {
      pill.origin.y = min(crop.maxY, room.maxY) - gap - pill.height
      pill.origin.x -= gap
    }
    pill.origin.x = max(room.minX, min(pill.minX, room.maxX - pill.width))
    pill.origin.y = max(room.minY, pill.minY)
    pill = backingAlignedRect(pill, options: .alignAllEdgesNearest)

    NSGraphicsContext.saveGraphicsState()
    Elevation(y: 1, blur: 4, opacity: 0.3).nsShadow.set()
    DesignColor.surface.nsColor.setFill()
    NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6).fill()
    NSGraphicsContext.restoreGraphicsState()
    text.draw(
      at: CGPoint(x: pill.midX - textSize.width / 2, y: pill.midY - textSize.height / 2))
  }

  func updateCropCursor(at point: CGPoint) {
    switch editor.cropPart(at: point, tolerance: toleranceInPixels) {
    case .handle(let handle):
      NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
    case .inside:
      (editor.isDragging ? NSCursor.closedHand : .openHand).set()
    case .outside:
      NSCursor.crosshair.set()
    }
  }

  /// Applies the crop when `event` is a double-click inside it. Returns whether it did.
  func applyCrop(with event: NSEvent) -> Bool {
    guard editor.isCropping, event.clickCount == 2,
      editor.content.crop.contains(imagePoint(at: location(of: event)))
    else { return false }
    editor.applyCrop()
    return true
  }

  /// Moves the crop when `event` is an arrow key: by 1 pixel, with ⇧ by 10, and with ⌥ only its
  /// right and bottom edges. Returns whether it did.
  func nudgeCrop(with event: NSEvent) -> Bool {
    guard editor.isCropping else { return false }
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
    editor.nudgeCrop(
      by: distance, resizing: event.modifierFlags.contains(.option), at: event.timestamp)
    return true
  }
}

extension DragModifiers {
  init(_ flags: NSEvent.ModifierFlags) {
    self = []
    if flags.contains(.shift) { insert(.shift) }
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
