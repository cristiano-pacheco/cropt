import AppKit
import CroptCore

/// The pictures of one Annotation above all images. They are drawn again only when they look
/// different, as in `AnnotationLayer`.
final class OverlayLayer: CALayer {
  private let normal = CALayer()
  private let multiplied = CALayer()
  private let lightened = CALayer()
  /// What the pictures show.
  private var drawn: BoardScene.PlacedOverlay?
  private var scale: CGFloat = 0
  /// What they cover, in the measures of the Annotation.
  private var area = CGRect.zero

  /// Core Animation copies a layer this way while something moves.
  override init(layer: Any) { super.init(layer: layer) }

  override init() {
    super.init()
    for part in [normal, multiplied, lightened] { part.minificationFilter = .trilinear }
    multiplied.compositingFilter = "multiplyBlendMode"
    lightened.compositingFilter = "lightenBlendMode"
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("OverlayLayer is only created in code")
  }

  /// Shows `overlay` at its place, and moves it there with `motion` if it was somewhere else.
  func show(
    _ overlay: BoardScene.PlacedOverlay, screenPixelsPerPoint: CGFloat, isResting: Bool,
    _ motion: Motion?
  ) {
    let newScale = overlay.toBoard.a * screenPixelsPerPoint
    let isNew = drawn == nil
    let looksSame = drawn?.hasSamePictures(as: overlay) ?? false
    if !looksSame || isResting && abs(scale - newScale) >= 0.001 * newScale {
      let pictures = overlay.pictures(scale: newScale)
      area = pictures?.area ?? .zero
      normal.contents = pictures?.normal
      multiplied.contents = pictures?.multiplied
      lightened.contents = pictures?.lightened
      let parts = overlay.isTint ? [multiplied, lightened] : [normal]
      if sublayers?.elementsEqual(parts, by: ===) != true { sublayers = parts }
      (drawn, scale) = (overlay, newScale)
    }
    move(to: area.applying(overlay.toBoard), isNew ? nil : motion)
    for part in sublayers ?? [] { part.frame = bounds }
  }
}
