import AppKit
import CroptCore

/// Shows a `BoardScene` with one layer for each image. Moving the page then changes one transform,
/// and nothing is drawn again.
@MainActor
final class BoardLayers {
  /// Under the page, only in the window. The Export ends where the page does.
  private static let pageShadow = Elevation.image
  private static let glide = "glide"

  /// The layer to put in a view whose y grows downwards.
  let root = CALayer()
  /// In points of the Board.
  private let world = CALayer()
  private let page = CALayer()
  /// Screen pixels for each point of the Board.
  private var density: CGFloat = 0
  private var pictures: [BoardImage.ID: PictureLayer] = [:]

  init() {
    world.anchorPoint = .zero
    page.backgroundColor = BoardScene.paper
    page.shadowColor = DesignColor.text.nsColor.cgColor
    page.shadowOpacity = Float(Self.pageShadow.opacity)
    root.addSublayer(world)
    world.addSublayer(page)
  }

  /// Shows `scene`, where `move` put it last.
  func show(_ scene: BoardScene) {
    change {
      showPage(scene.page)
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
        layer.show(picture)
        layer.keepSharp(atDensity: density)
      }
    }
  }

  /// Moves everything with one transform, from points of the Board to points of the view, and draws
  /// no image again. `screenScale` is how many screen pixels fit in a point of the view. With a
  /// `motion`, everything glides there from where it is seen now.
  func move(to place: CGAffineTransform, screenScale: CGFloat, motion: Motion? = nil) {
    change {
      let seen = (world.presentation() ?? world).transform
      world.removeAnimation(forKey: Self.glide)
      world.setAffineTransform(place)
      if let motion, motion.moves {
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = seen
        animation.duration = motion.duration
        animation.timingFunction = CAMediaTimingFunction(name: motion.timing)
        world.add(animation, forKey: Self.glide)
      }
      guard density != place.a * screenScale else { return }
      density = place.a * screenScale
      showPageShadow()
      for layer in pictures.values { layer.keepSharp(atDensity: density) }
    }
  }

  /// Without the movements that Core Animation adds by itself.
  private func change(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
  }

  private func showPage(_ frame: CGRect) {
    page.isHidden = frame.isEmpty
    guard page.frame != frame else { return }
    page.frame = frame
    page.shadowPath = unsafe CGPath(rect: page.bounds, transform: nil)
  }

  /// The same on screen at every zoom, because it belongs to the window and not to the Board.
  private func showPageShadow() {
    let zoom = world.affineTransform().a
    page.shadowRadius = Self.pageShadow.blur / 2 / zoom
    page.shadowOffset = CGSize(width: 0, height: Self.pageShadow.y / zoom)
  }
}

/// One image: a white sheet with a shadow, and the pixels with round corners on it. A layer that
/// cuts its corners would also cut its shadow.
private final class PictureLayer: CALayer {
  private let pixels = CALayer()
  /// Points of the Board for each pixel of the image.
  private var pointsPerPixel: CGFloat = 1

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

  /// Pixels enlarged in whole steps stay sharp squares, as in the Export. Otherwise some would be
  /// wider than others. `density` is the number of screen pixels for each point of the Board.
  func keepSharp(atDensity density: CGFloat) {
    let zoom = density * pointsPerPixel
    let filter: CALayerContentsFilter = abs(zoom - zoom.rounded()) < 0.001 ? .nearest : .linear
    if pixels.magnificationFilter != filter { pixels.magnificationFilter = filter }
  }

  func show(_ picture: BoardScene.Picture) {
    pointsPerPixel = picture.frame.width / CGFloat(picture.flat.width)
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
