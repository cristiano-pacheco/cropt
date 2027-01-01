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

  /// Where it goes below the bottom right corner of `area`, or inside it when `room` ends there.
  func origin(beside area: CGRect, within room: CGRect) -> CGPoint {
    let gap = Metrics.Space.medium
    let room = room.insetBy(dx: Metrics.Space.tiny, dy: Metrics.Space.tiny)
    var origin = CGPoint(x: area.maxX - size.width, y: area.maxY + gap)
    if origin.y + size.height > room.maxY {
      origin.x -= gap
      origin.y = min(area.maxY, room.maxY) - gap - size.height
    }
    origin.x = max(room.minX, min(origin.x, room.maxX - size.width))
    origin.y = max(room.minY, origin.y)
    return origin
  }

  /// Draws it below the bottom right corner of `area`, or inside it when `room` ends there.
  @MainActor
  func draw(beside area: CGRect, within room: CGRect, in view: NSView) {
    draw(at: origin(beside: area, within: room), in: view)
  }
}

/// An `OverlayLabel` in a small view of its own, for a surface that is too large to be drawn.
@MainActor
final class OverlayLabelView: NSView {
  /// Room for the shadow.
  private static let margin: CGFloat = 8
  private var text = ""

  /// Nothing to see until `show`.
  init() {
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
  }

  /// Shows `text` at once.
  convenience init(_ text: String) {
    self.init()
    show(text)
    setFrameSize(size(of: OverlayLabel(text)))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("OverlayLabelView is only created in code")
  }

  override var isFlipped: Bool { true }
  // A drag can start on it.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows `text` beside `area` of the view it is in. See `OverlayLabel.origin`.
  func show(_ text: String, beside area: CGRect, within room: CGRect) {
    show(text)
    let label = OverlayLabel(text)
    let pill = CGRect(origin: label.origin(beside: area, within: room), size: label.size)
    // On whole pixels, or the letters would be blurred.
    let aligned = unsafe superview?.backingAlignedRect(pill, options: .alignAllEdgesNearest) ?? pill
    frame = CGRect(origin: aligned.origin, size: label.size)
      .insetBy(dx: -Self.margin, dy: -Self.margin)
  }

  private func show(_ text: String) {
    guard text != self.text else { return }
    self.text = text
    setAccessibilityLabel(text)
    needsDisplay = true
  }

  private func size(of label: OverlayLabel) -> CGSize {
    CGSize(width: label.size.width + 2 * Self.margin, height: label.size.height + 2 * Self.margin)
  }

  override func draw(_ dirtyRect: NSRect) {
    OverlayLabel(text).draw(at: CGPoint(x: Self.margin, y: Self.margin), in: self)
  }
}
