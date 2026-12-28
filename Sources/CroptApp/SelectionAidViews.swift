import AppKit
import CroptCore

/// Covers a display with its frozen image. The layer shows it, so nothing is drawn again while the
/// user drags.
@MainActor
final class FrozenImageView: NSView {
  init(_ image: CGImage, size: CGSize) {
    super.init(frame: CGRect(origin: .zero, size: size))
    wantsLayer = true
    layer?.contents = image
    layer?.contentsGravity = .resize
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("FrozenImageView is only created in code")
  }

  // Keeps AppKit from replacing the image with a drawing of an empty view.
  override var wantsUpdateLayer: Bool { true }

  /// Lets go of the image now. macOS may keep a closed window for a while.
  func close() {
    layer?.contents = nil
  }
}

/// One line of the crosshair, or one inside the magnifier: half white and half shade, so it
/// is visible on anything. The pixel edge it marks is where the two halves meet.
enum GuideLine {
  /// In points.
  static let width: CGFloat = 2

  static func drawVertical(at x: CGFloat, height: CGFloat) {
    DesignColor.selectionShadow.nsColor.setFill()
    CGRect(x: x - 1, y: 0, width: 1, height: height).fill()
    DesignColor.surface.nsColor.setFill()
    CGRect(x: x, y: 0, width: 1, height: height).fill()
  }

  static func drawHorizontal(at y: CGFloat, width: CGFloat) {
    DesignColor.selectionShadow.nsColor.setFill()
    CGRect(x: 0, y: y - 1, width: width, height: 1).fill()
    DesignColor.surface.nsColor.setFill()
    CGRect(x: 0, y: y, width: width, height: 1).fill()
  }
}

/// One line across the whole display. It only moves, so it is drawn once.
@MainActor
final class CrosshairLineView: NSView {
  private let isVertical: Bool

  /// Creates a hidden line for a display of `size`.
  init(isVertical: Bool, size: CGSize) {
    self.isVertical = isVertical
    super.init(
      frame: CGRect(
        x: 0, y: 0, width: isVertical ? GuideLine.width : size.width,
        height: isVertical ? size.height : GuideLine.width))
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("CrosshairLineView is only created in code")
  }

  /// Goes through `corner`, or disappears when it is `nil`.
  func move(to corner: CGPoint?) {
    isHidden = corner == nil
    guard let corner else { return }
    setFrameOrigin(
      isVertical
        ? CGPoint(x: corner.x - GuideLine.width / 2, y: 0)
        : CGPoint(x: 0, y: corner.y - GuideLine.width / 2))
  }

  override var isFlipped: Bool { true }
  // The pointer is always on the line, and the drag belongs to the view below.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    if isVertical {
      GuideLine.drawVertical(at: GuideLine.width / 2, height: bounds.height)
    } else {
      GuideLine.drawHorizontal(at: GuideLine.width / 2, width: bounds.width)
    }
  }
}

/// Shows the pixels around the pointer enlarged. The lines meet where the area starts or ends.
@MainActor
final class MagnifierView: NSView {
  /// The pixels to show, or `nil` to show nothing.
  var pixels: CGImage? {
    didSet {
      isHidden = pixels == nil
      needsDisplay = true
    }
  }

  init() {
    super.init(frame: .zero)
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("MagnifierView is only created in code")
  }

  // Lines and images use the same direction as the display.
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  // The shadow is outside.
  override var clipsToBounds: Bool {
    get { false }
    set {}
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let pixels, let context = NSGraphicsContext.current?.cgContext else { return }
    let shape = NSBezierPath(
      roundedRect: bounds, xRadius: Metrics.thumbnailRadius, yRadius: Metrics.thumbnailRadius)
    NSGraphicsContext.saveGraphicsState()
    Elevation.popover.nsShadow.set()
    DesignColor.surface.nsColor.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    context.saveGState()
    shape.addClip()
    context.saveGState()
    // Every pixel becomes a sharp square.
    context.interpolationQuality = .none
    // Core Graphics draws images upwards, and this view measures downwards.
    context.translateBy(x: 0, y: bounds.height)
    context.scaleBy(x: 1, y: -1)
    context.draw(pixels, in: bounds)
    context.restoreGState()
    GuideLine.drawVertical(at: bounds.midX, height: bounds.height)
    GuideLine.drawHorizontal(at: bounds.midY, width: bounds.width)

    // Half of each line is cut off by the clip.
    shape.lineWidth = 7
    DesignColor.surfaceEdge.nsColor.setStroke()
    shape.stroke()
    shape.lineWidth = 6
    DesignColor.surface.nsColor.setStroke()
    shape.stroke()
    shape.lineWidth = 1
    DesignColor.surfaceEdge.nsColor.setStroke()
    shape.stroke()
    context.restoreGState()
  }
}
