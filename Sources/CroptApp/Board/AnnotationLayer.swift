import AppKit
import CroptCore

/// The picture of one Annotation, on the layer of its image. Drawing it takes longer than a frame may,
/// so it is only drawn again when it looks different, or when it became too rough or too fine.
final class AnnotationLayer: CALayer {
  /// What the picture shows.
  private var drawn: AnnotatedImage?
  private var scale: CGFloat = 0
  private var radius: CGFloat = 0
  /// What it covers, in pixels of the image.
  private var area = CGRect.zero

  override init() {
    super.init()
    minificationFilter = .trilinear
  }

  /// Core Animation copies a layer this way while something moves.
  override init(layer: Any) { super.init(layer: layer) }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("AnnotationLayer is only created in code")
  }

  /// Shows the Annotation with this `id` on the image, which has `size` now. Until everything
  /// `isResting`, the picture keeps the scale it was drawn at.
  func show(
    _ id: AnnotationID, of picture: BoardScene.Picture, on size: CGSize,
    screenPixelsPerPoint: CGFloat, isResting: Bool
  ) {
    let crop = picture.image.content.crop
    let pointsPerPixel = size.width / crop.width
    let newScale = pointsPerPixel * screenPixelsPerPoint
    let newRadius = picture.cornerRadius / pointsPerPixel
    let looksSame = drawn.map { picture.image.hasSamePicture(of: id, as: $0) } ?? false
    let fits = abs(scale - newScale) < 0.001 * newScale && abs(radius - newRadius) < 0.01
    if !looksSame || isResting && !fits {
      let new = picture.image.picture(of: id, scale: newScale, cornerRadius: newRadius)
      contents = new?.image
      area = new?.area ?? .zero
      (drawn, scale, radius) = (picture.image, newScale, newRadius)
    }
    frame = CGRect(
      x: (area.minX - crop.minX) * pointsPerPixel, y: (area.minY - crop.minY) * pointsPerPixel,
      width: area.width * pointsPerPixel, height: area.height * pointsPerPixel)
  }
}
