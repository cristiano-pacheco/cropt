import AppKit
import CroptCore

/// The frame of the crop over an image, in the Editor and on the Board. It is never part of the
/// Export.
@MainActor
struct CropFrame {
  let editing: ImageEditing
  /// From the pixels of the image to `view`.
  let place: CGAffineTransform
  /// What is seen of the image, in its pixels.
  let area: CGRect
  /// The flipped view to draw in.
  let view: NSView

  func draw() {
    // On whole pixels of the display, or thin lines would look soft.
    let crop = view.backingAlignedRect(
      editing.content.crop.applying(place), options: .alignAllEdgesNearest)
    let shade = NSBezierPath(rect: area.applying(place))
    shade.append(NSBezierPath(rect: crop))
    shade.windingRule = .evenOdd
    NSColor.black.withAlphaComponent(0.5).setFill()
    shade.fill()

    if editing.isDragging { drawThirds(of: crop) }
    drawCropHandles(around: crop)
    drawSnapLines()
    if editing.isDragging {
      let size = editing.content.crop.size
      OverlayLabel("\(Int(size.width)) × \(Int(size.height))")
        .draw(beside: crop, within: view.visibleRect, in: view)
    }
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
        let line = view.backingAlignedRect(line, options: .alignAllEdgesNearest)
        NSColor.black.withAlphaComponent(0.18).setFill()
        line.insetBy(dx: dx, dy: dy).intersection(crop).fill(using: .sourceOver)
        NSColor.white.withAlphaComponent(0.75).setFill()
        line.fill(using: .sourceOver)
      }
    }
  }

  /// Shows what the crop caught hold of, across the whole image.
  private func drawSnapLines() {
    let snap = editing.cropSnap
    let image = area.applying(place)
    DesignColor.accent.nsColor.setFill()
    if let x = snap.x {
      let place = CGPoint(x: x, y: 0).applying(place).x
      let line = CGRect(x: place - 0.5, y: image.minY, width: 1, height: image.height)
      view.backingAlignedRect(line, options: .alignAllEdgesNearest).fill()
    }
    if let y = snap.y {
      let place = CGPoint(x: 0, y: y).applying(place).y
      let line = CGRect(x: image.minX, y: place - 0.5, width: image.width, height: 1)
      view.backingAlignedRect(line, options: .alignAllEdgesNearest).fill()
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
}

extension ImageEditing {
  /// Shows what a press at `point`, in pixels of the image, would do to the crop.
  func setCropCursor(at point: CGPoint, tolerance: CGFloat) {
    switch cropPart(at: point, tolerance: tolerance) {
    case .handle(let handle):
      NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
    case .inside:
      (isDragging ? NSCursor.closedHand : .openHand).set()
    case .outside:
      NSCursor.crosshair.set()
    }
  }
}
