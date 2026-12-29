import AppKit
import CroptCore

/// Shows a `BoardScene` with one layer for each image. Moving the page then changes one transform,
/// and nothing is drawn again.
@MainActor
final class BoardLayers {
  /// Under the page, only in the window. The Export ends where the page does.
  private static let pageShadow = Elevation.image

  /// The layer to put in a view whose y grows downwards.
  let root = CALayer()
  /// In points of the Board.
  private let world = CALayer()
  private let page = CALayer()
  private var pictures: [BoardImage.ID: PictureLayer] = [:]

  init() {
    world.anchorPoint = .zero
    page.backgroundColor = BoardScene.paper
    page.shadowColor = DesignColor.text.nsColor.cgColor
    page.shadowOpacity = Float(Self.pageShadow.opacity)
    root.addSublayer(world)
    world.addSublayer(page)
  }

  /// Shows `scene`. `place` turns points of the Board into points of the view, and `screenScale` is
  /// how many screen pixels fit in one of those.
  func show(_ scene: BoardScene, at place: CGAffineTransform, screenScale: CGFloat) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    world.setAffineTransform(place)
    showPage(scene.page, zoom: place.a)
    let ids = Set(scene.pictures.map(\.id))
    for (id, layer) in pictures where !ids.contains(id) {
      layer.removeFromSuperlayer()
      pictures[id] = nil
    }
    for (index, picture) in scene.pictures.enumerated() {
      let layer = pictures[picture.id] ?? PictureLayer()
      if pictures[picture.id] == nil {
        pictures[picture.id] = layer
        world.addSublayer(layer)
      }
      layer.zPosition = CGFloat(index + 1)
      layer.show(picture, screenPixelsPerPoint: place.a * screenScale)
    }
  }

  private func showPage(_ frame: CGRect, zoom: CGFloat) {
    page.isHidden = frame.isEmpty
    page.frame = frame
    // The same on screen at every zoom, because it belongs to the window and not to the Board.
    page.shadowRadius = Self.pageShadow.blur / 2 / zoom
    page.shadowOffset = CGSize(width: 0, height: Self.pageShadow.y / zoom)
    page.shadowPath = unsafe CGPath(rect: page.bounds, transform: nil)
  }
}

/// One image: a white sheet with a shadow, and the pixels with round corners on it. A layer that
/// cuts its corners would also cut its shadow.
private final class PictureLayer: CALayer {
  private let pixels = CALayer()

  override init() {
    super.init()
    backgroundColor = BoardScene.paper
    shadowColor = .black
    shadowOpacity = Float(BoardScene.shadow.opacity)
    shadowRadius = BoardScene.shadow.blur / 2
    shadowOffset = CGSize(width: 0, height: BoardScene.shadow.y)
    pixels.masksToBounds = true
    // Smaller copies for the graphics hardware. Without them, small text flickers.
    pixels.minificationFilter = .trilinear
    addSublayer(pixels)
  }

  /// Core Animation copies a layer this way while something moves.
  override init(layer: Any) { super.init(layer: layer) }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("PictureLayer is only created in code")
  }

  func show(_ picture: BoardScene.Picture, screenPixelsPerPoint: CGFloat) {
    // Pixels enlarged in whole steps stay sharp squares, as in the Export. Otherwise some would be
    // wider than others.
    let zoom = picture.frame.width * screenPixelsPerPoint / CGFloat(picture.flat.width)
    pixels.magnificationFilter = abs(zoom - zoom.rounded()) < 0.001 ? .nearest : .linear
    if (pixels.contents as AnyObject?) !== picture.flat { pixels.contents = picture.flat }
    guard frame != picture.frame || cornerRadius != picture.cornerRadius else { return }
    frame = picture.frame
    pixels.frame = bounds
    cornerRadius = picture.cornerRadius
    pixels.cornerRadius = picture.cornerRadius
    // Without a path, Core Animation works out the shadow from the pixels for each frame.
    shadowPath = unsafe CGPath(
      roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
  }
}
