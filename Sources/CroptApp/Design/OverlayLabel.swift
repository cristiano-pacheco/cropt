import AppKit

/// A short text on a white pill, drawn over an image or over the screen, such as the size of what
/// the user drags.
struct OverlayLabel {
  static let height: CGFloat = 24
  static var font: NSFont { .monospacedDigitSystemFont(ofSize: 12, weight: .medium) }

  private let text: NSAttributedString

  init(_ text: String) {
    self.text = NSAttributedString(
      string: text,
      attributes: [
        .font: Self.font,
        .foregroundColor: DesignColor.text.nsColor,
      ])
  }

  var size: CGSize {
    CGSize(width: ceil(text.size().width) + 2 * Metrics.Space.medium, height: Self.height)
  }

  /// Draws it at `origin`, in a view that measures from its top.
  @MainActor
  func draw(at origin: CGPoint, in view: NSView) {
    let pill = view.backingAlignedRect(
      CGRect(origin: origin, size: size), options: .alignAllEdgesNearest)
    NSGraphicsContext.saveGraphicsState()
    Elevation(y: 1, blur: 4, opacity: 0.3).nsShadow.set()
    DesignColor.surface.nsColor.setFill()
    NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6).fill()
    NSGraphicsContext.restoreGraphicsState()
    let textSize = text.size()
    text.draw(
      at: CGPoint(x: pill.midX - textSize.width / 2, y: pill.midY - textSize.height / 2))
  }

  /// Draws it below the bottom right corner of `area`, or inside it when `room` ends there.
  @MainActor
  func draw(beside area: CGRect, within room: CGRect, in view: NSView) {
    let gap = Metrics.Space.medium
    let room = room.insetBy(dx: Metrics.Space.tiny, dy: Metrics.Space.tiny)
    var origin = CGPoint(x: area.maxX - size.width, y: area.maxY + gap)
    if origin.y + size.height > room.maxY {
      origin.x -= gap
      origin.y = min(area.maxY, room.maxY) - gap - size.height
    }
    origin.x = max(room.minX, min(origin.x, room.maxX - size.width))
    origin.y = max(room.minY, origin.y)
    draw(at: origin, in: view)
  }
}
