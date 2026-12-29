import AppKit
import CroptCore

/// Shows a `BoardScene` with one layer for each image. Moving the page or an image then changes one
/// transform, and nothing is drawn again.
///
/// What goes to a new place by itself is moved by Core Animation, without work on the main thread.
/// The layers have their final places at once, so a click during the movement counts.
@MainActor
final class BoardLayers {
  /// What the window shows about the images. None of it is in the Export.
  struct Marks {
    var selection: Set<BoardImage.ID> = []
    /// The image under the pointer.
    var hovered: BoardImage.ID?
    /// The images that follow the pointer over a tidy layout, and where they are. The scene has the
    /// places where they will land.
    var lifted: [BoardImage.ID: CGRect] = [:]
    /// The images that follow the pointer in Free.
    var held: Set<BoardImage.ID> = []
    /// The image whose corner the pointer holds.
    var resized: BoardImage.ID?
    /// The Annotation that the user chose. It is where its handles and the insertion point are.
    var annotation: AnnotationID?
    /// Where the only selected image can be resized.
    var corners: [BoxHandle] = []
    /// What the image in the hand has caught hold of.
    var snap = BoardSnap()
    /// The area being drawn to select images.
    var marquee: CGRect?
  }

  /// Under the page, only in the window. The Export ends where the page does.
  private static let pageShadow = Elevation.image

  /// The layer to put in a view whose y grows downwards.
  let root = CALayer()
  /// In points of the Board. Lines in it are divided by the zoom, so they keep their width on screen.
  private let world = CALayer()
  private let page = CALayer()
  /// Stands for "transparent" on the page. Its squares keep their size on screen.
  private let checkerboard = CALayer()
  private var pictures: [BoardImage.ID: PictureLayer] = [:]
  /// The Annotations above all images.
  private var overlays: [AnnotationID: OverlayLayer] = [:]
  private var outlines: [BoardImage.ID: OutlineLayer] = [:]
  /// Where the lifted images will land.
  private var slots: [CALayer] = []
  /// Around several selected images.
  private let group = CAShapeLayer()
  private let guides = BoardGuideLayer()
  private let marquee = CALayer()

  init() {
    world.anchorPoint = .zero
    page.shadowColor = DesignColor.text.nsColor.cgColor
    page.shadowOpacity = Float(Self.pageShadow.opacity)
    checkerboard.anchorPoint = .zero
    checkerboard.backgroundColor =
      NSColor(patternImage: Checkerboard.tile(square: 8)).cgColor
    page.addSublayer(checkerboard)
    group.fillColor = nil
    group.strokeColor = DesignColor.accent.nsColor.cgColor
    marquee.backgroundColor = DesignColor.accentArea.nsColor.cgColor
    marquee.borderColor = DesignColor.accent.nsColor.cgColor
    root.addSublayer(world)
  }

  /// Shows `scene` with `marks`. `place` turns points of the Board into points of the view, and
  /// `screenScale` is how many screen pixels fit in one of those. `motion` is how things get to a new
  /// place, or `nil` for at once, and `glide` is the same for the whole Board. While nothing is
  /// `isResting`, Annotations may stay a little rough.
  func show(
    _ scene: BoardScene, marks: Marks, at place: CGAffineTransform, screenScale: CGFloat,
    isResting: Bool, motion: Motion?, glide: Motion?
  ) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    // While the user resizes an image, the others keep up with it.
    let motion = marks.resized == nil ? motion?.following(.current) : nil
    // New ones fade in at their places instead of coming from somewhere.
    let known = Set(pictures.keys)
    let landing = scene.pictures.filter { marks.lifted[$0.id] != nil }
    // The order comes first, because a layer that changes its place among the others may lose its
    // animations.
    makeLayers(for: scene, marks, slotCount: landing.count)
    order(scene, lifted: marks.lifted)
    moveWorld(to: place, known.isEmpty ? nil : glide?.following(.current))
    // What follows the pointer in Free takes the page with it at once.
    showPage(scene, zoom: place.a, known.isEmpty || !marks.held.isEmpty ? nil : motion)
    for picture in scene.pictures {
      show(
        picture, isNew: !known.contains(picture.id), marks: marks, zoom: place.a,
        screenScale: screenScale, isResting: isResting, motion)
    }
    for overlay in scene.overlays {
      // What follows an image in the hand goes with it at once, and the rest with the others.
      let isHeld =
        overlay.id == marks.annotation
        || overlay.images.contains {
          marks.lifted[$0] != nil || marks.held.contains($0)
        }
      overlays[overlay.id]?.show(
        scene.place(overlay, seenAt: marks.lifted), screenPixelsPerPoint: place.a * screenScale,
        isResting: isResting, isHeld ? nil : motion)
    }
    showSlots(landing, zoom: place.a)
    showGroup(of: scene, marks, zoom: place.a, screenScale: screenScale)
    guides.show(
      marks.snap, resized: scene.pictures.first { $0.id == marks.resized }?.frame, at: place,
      within: root.superlayer?.bounds ?? .infinite, screenScale: screenScale)
    marquee.isHidden = marks.marquee == nil
    if let area = marks.marquee {
      marquee.frame = area
      marquee.borderWidth = 1 / place.a
    }
  }

  // MARK: Which layers there are

  private func makeLayers(for scene: BoardScene, _ marks: Marks, slotCount: Int) {
    let ids = scene.pictures.map(\.id)
    pictures = Dictionary(uniqueKeysWithValues: ids.map { ($0, pictures[$0] ?? PictureLayer()) })
    overlays = Dictionary(
      uniqueKeysWithValues: scene.overlays.map { ($0.id, overlays[$0.id] ?? OverlayLayer()) })
    let outlined = ids.filter { marks.selection.contains($0) || marks.hovered == $0 }
    outlines = Dictionary(
      uniqueKeysWithValues: outlined.map { ($0, outlines[$0] ?? OutlineLayer()) })
    while slots.count < slotCount {
      let slot = CALayer()
      slot.backgroundColor = DesignColor.accentTint.nsColor.cgColor
      slot.borderColor = DesignColor.accent.nsColor.cgColor
      slots.append(slot)
    }
  }

  /// Puts the layers on each other: the page, the images, the Annotations above them, and on top
  /// what marks the images.
  private func order(_ scene: BoardScene, lifted: [BoardImage.ID: CGRect]) {
    let ids = scene.pictures.map(\.id)
    let stack = ids.filter { lifted[$0] == nil } + ids.filter { lifted[$0] != nil }
    let new =
      [page] + slots + stack.compactMap { pictures[$0] }
      + scene.overlays.compactMap { overlays[$0.id] } + ids.compactMap { outlines[$0] }
      + [group, guides, marquee]
    if world.sublayers?.elementsEqual(new, by: ===) != true { world.sublayers = new }
  }

  // MARK: Where they are

  private func moveWorld(to place: CGAffineTransform, _ motion: Motion?) {
    guard world.affineTransform() != place else { return }
    let old = (world.presentation() ?? world).transform
    world.setAffineTransform(place)
    world.removeAnimation(forKey: CALayer.glide)
    world.fly(from: old, motion, as: CALayer.glide)
  }

  private func showPage(_ scene: BoardScene, zoom: CGFloat, _ motion: Motion?) {
    page.isHidden = scene.page.isEmpty
    page.move(to: scene.page, motion)
    page.backgroundColor = scene.background.color
    checkerboard.isHidden = scene.background.color != nil
    checkerboard.setAffineTransform(CGAffineTransform(scaleX: 1 / zoom, y: 1 / zoom))
    checkerboard.bounds.size = CGSize(
      width: page.bounds.width * zoom, height: page.bounds.height * zoom)
    // The same on screen at every zoom, because it belongs to the window and not to the Board.
    page.shadowRadius = Self.pageShadow.blur / 2 / zoom
    page.shadowOffset = CGSize(width: 0, height: Self.pageShadow.y / zoom)
    if page.shadowPath?.boundingBoxOfPath != page.bounds {
      page.shadowPath = unsafe CGPath(rect: page.bounds, transform: nil)
    }
  }

  private func show(
    _ picture: BoardScene.Picture, isNew: Bool, marks: Marks, zoom: CGFloat, screenScale: CGFloat,
    isResting: Bool, _ motion: Motion?
  ) {
    guard let layer = pictures[picture.id] else { return }
    let lifted = marks.lifted[picture.id]
    let frame = lifted ?? picture.frame
    // What the pointer holds goes with it at once.
    let motion = lifted != nil || marks.held.contains(picture.id) ? nil : motion
    layer.isLifted = lifted != nil
    layer.show(picture, at: frame, screenPixelsPerPoint: zoom * screenScale)
    var start = frame
    if isNew { layer.appear(motion, at: frame) } else { start = layer.move(to: frame, motion) }
    layer.layOut()
    layer.showAnnotations(
      of: picture, screenPixelsPerPoint: zoom * screenScale, isResting: isResting)
    guard let outline = outlines[picture.id] else { return }
    // It makes the same movement as its image.
    outline.move(to: frame, from: start, motion)
    outline.isSelected = marks.selection.contains(picture.id)
    outline.layOut(
      radius: picture.cornerRadius, corners: outline.isSelected ? marks.corners : [], zoom: zoom)
  }

  private func showSlots(_ landing: [BoardScene.Picture], zoom: CGFloat) {
    for (index, slot) in slots.enumerated() {
      slot.isHidden = index >= landing.count
      guard index < landing.count else { continue }
      slot.frame = landing[index].frame
      slot.cornerRadius = landing[index].cornerRadius
      slot.borderWidth = 2 / zoom
    }
  }

  private func showGroup(of scene: BoardScene, _ marks: Marks, zoom: CGFloat, screenScale: CGFloat)
  {
    let frames = scene.pictures.filter { marks.selection.contains($0.id) }
      .map { marks.lifted[$0.id] ?? $0.frame }
    group.isHidden = frames.count < 2
    guard frames.count > 1 else { return }
    let all = frames.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -6 / zoom, dy: -6 / zoom)
    group.contentsScale = screenScale * max(1, zoom)
    group.lineWidth = 1 / zoom
    group.lineDashPattern = [4 / zoom, 3 / zoom].map { NSNumber(value: Double($0)) }
    group.path = unsafe CGPath(rect: all, transform: nil)
  }
}

/// One image: a white sheet with a shadow, and the pixels with round corners on it. A layer that
/// cuts its corners would also cut its shadow.
private final class PictureLayer: CALayer {
  private let pixels = CALayer()
  /// Above the pixels, and not cut at the edge of the image. Images in front cover them too.
  private var annotations: [AnnotationID: AnnotationLayer] = [:]
  /// The corners that `shadowPath` was made for.
  private var pathRadius: CGFloat = -1
  /// Whether the user holds it over the others. It is then further away from the page.
  var isLifted = false {
    didSet { if isLifted != oldValue { updateShadow() } }
  }

  override init() {
    super.init()
    backgroundColor = BoardScene.paper
    shadowColor = .black
    updateShadow()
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

  private func updateShadow() {
    let (scene, lifted) = (BoardScene.shadow, Elevation.lifted)
    shadowOpacity = isLifted ? Float(lifted.opacity) : Float(scene.opacity)
    shadowRadius = (isLifted ? lifted.blur : scene.blur) / 2
    shadowOffset = CGSize(width: 0, height: isLifted ? lifted.y : scene.y)
  }

  func show(
    _ picture: BoardScene.Picture, at frame: CGRect, screenPixelsPerPoint: CGFloat
  ) {
    // Pixels enlarged in whole steps stay sharp squares, as in the Export. Otherwise some would be
    // wider than others.
    let zoom = frame.width * screenPixelsPerPoint / CGFloat(picture.flat.width)
    pixels.magnificationFilter = abs(zoom - zoom.rounded()) < 0.001 ? .nearest : .linear
    if (pixels.contents as AnyObject?) !== picture.flat { pixels.contents = picture.flat }
    cornerRadius = picture.sheetRadius
    pixels.cornerRadius = picture.cornerRadius
  }

  /// Puts the pixels and the shadow around the size it has now.
  func layOut() {
    guard pixels.frame != bounds || pathRadius != cornerRadius else { return }
    pixels.frame = bounds
    pathRadius = cornerRadius
    // Without a path, Core Animation works out the shadow from the pixels for each frame.
    shadowPath = unsafe CGPath(
      roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
  }

  /// Puts the Annotations on the image. It draws only those that look different now.
  func showAnnotations(
    of picture: BoardScene.Picture, screenPixelsPerPoint: CGFloat, isResting: Bool
  ) {
    let ids = picture.image.content.annotations.map(\.id)
    guard !ids.isEmpty || !annotations.isEmpty else { return }
    annotations = Dictionary(
      uniqueKeysWithValues: ids.map { ($0, annotations[$0] ?? AnnotationLayer()) })
    let new = [pixels] + ids.compactMap { annotations[$0] }
    if sublayers?.elementsEqual(new, by: ===) != true { sublayers = new }
    for (id, layer) in annotations {
      layer.show(
        id, of: picture, on: bounds.size, screenPixelsPerPoint: screenPixelsPerPoint,
        isResting: isResting)
    }
  }

  /// Fades in, and grows a little.
  func appear(_ motion: Motion?, at frame: CGRect) {
    self.frame = frame
    guard let motion else { return }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.duration = motion.duration
    fade.timingFunction = CAMediaTimingFunction(name: motion.timing)
    add(fade, forKey: "fade")
    fly(from: CATransform3DMakeScale(0.96, 0.96, 1), motion)
  }
}

/// The line around an image that is selected, or that the pointer is over.
private final class OutlineLayer: CALayer {
  private let halo = CALayer()
  private let line = CALayer()
  private var handles: [CALayer] = []
  var isSelected = false

  override init() {
    super.init()
    halo.borderColor = DesignColor.accentHalo.nsColor.cgColor
    addSublayer(halo)
    addSublayer(line)
  }

  override init(layer: Any) { super.init(layer: layer) }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("OutlineLayer is only created in code")
  }

  /// Half of each line lies on the image. Borders stay sharp at every zoom, unlike a shape.
  func layOut(radius: CGFloat, corners: [BoxHandle], zoom: CGFloat) {
    halo.isHidden = !isSelected
    line.borderColor = (isSelected ? DesignColor.accent : .accentHint).nsColor.cgColor
    for (layer, width) in [(halo, 3.5), (line, isSelected ? 1.5 : 2)] as [(CALayer, CGFloat)] {
      let half = width / 2 / zoom
      layer.frame = bounds.insetBy(dx: -half, dy: -half)
      layer.borderWidth = width / zoom
      layer.cornerRadius = radius + half
    }
    showHandles(at: corners, zoom: zoom)
  }

  /// White discs with a blue edge. They keep their size on screen.
  private func showHandles(at corners: [BoxHandle], zoom: CGFloat) {
    while handles.count < corners.count {
      let handle = CALayer()
      handle.backgroundColor = DesignColor.surface.nsColor.cgColor
      handle.borderColor = DesignColor.accent.nsColor.cgColor
      handles.append(handle)
      addSublayer(handle)
    }
    let size = Self.handleSize / zoom
    for (index, handle) in handles.enumerated() {
      handle.isHidden = index >= corners.count
      guard index < corners.count else { continue }
      let place = corners[index].position(on: bounds)
      handle.frame = CGRect(
        x: place.x - size / 2, y: place.y - size / 2, width: size, height: size)
      handle.cornerRadius = size / 2
      handle.borderWidth = 1.5 / zoom
    }
  }

  private static let handleSize: CGFloat = 10
}

extension CALayer {
  /// The name of the animation that takes a layer to its place.
  fileprivate static let flight = "flight"
  /// The name of the animation that takes the whole Board to another zoom or place.
  fileprivate static let glide = "glide"

  /// Gives the layer a new frame. With `motion`, it goes there from where it is seen now, or from
  /// `start`. Returns where that was.
  @discardableResult
  func move(to new: CGRect, from start: CGRect? = nil, _ motion: Motion?) -> CGRect {
    guard !frame.isAlmost(new) else {
      // Taken in the hand on its way, or movements were turned off: it stops there at once.
      if motion?.moves != true { removeAnimation(forKey: Self.flight) }
      return start ?? new
    }
    let old = start ?? (presentation() ?? self).frame
    frame = new
    removeAnimation(forKey: Self.flight)
    guard old != new, old.width > 0, new.width > 0, new.height > 0 else { return old }
    fly(
      from: CATransform3DMakeAffineTransform(
        CGAffineTransform(
          a: old.width / new.width, b: 0, c: 0, d: old.height / new.height,
          tx: old.midX - new.midX, ty: old.midY - new.midY)), motion)
    return old
  }

  /// Goes from `start` to its own transform.
  fileprivate func fly(
    from start: CATransform3D, _ motion: Motion?, as name: String = CALayer.flight
  ) {
    guard let motion, motion.moves else { return }
    let animation = CABasicAnimation(keyPath: "transform")
    animation.fromValue = start
    animation.duration = motion.duration
    animation.timingFunction = CAMediaTimingFunction(name: motion.timing)
    add(animation, forKey: name)
  }
}

extension CGRect {
  /// Whether both are the same place. A layer keeps its middle and its size, so the frame it gives
  /// back can differ in the last digit. Compared exactly, images at rest would move again and again.
  fileprivate func isAlmost(_ other: CGRect) -> Bool {
    let most = 0.001
    return abs(minX - other.minX) < most && abs(minY - other.minY) < most
      && abs(width - other.width) < most && abs(height - other.height) < most
  }
}
