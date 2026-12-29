import CoreGraphics

/// What part of the Board the window shows, and how large.
///
/// It is the only conversion between the two: "window" is the view of the Board, in points from its
/// top left corner, and "board" is in points of the Board. The Export never looks at it.
public struct BoardViewport: Equatable, Sendable {
  /// The space that stays free around the page when all of it is shown.
  private static let margin: CGFloat = 32
  /// How much of the images always stays in the window, so nobody gets lost on an empty surface.
  private static let rest: CGFloat = 80

  /// Points on screen for each point on the Board. Unlike in the Editor, 1 says nothing about
  /// pixels, because the images have different pixels per point.
  public private(set) var zoom: CGFloat = 1
  /// Whether it shows everything, and follows the size of the window.
  public private(set) var isFitted = true
  /// Where the origin of the Board is in the window. Not rounded, or many small steps would drift.
  private var origin = CGPoint.zero
  private(set) var room = CGSize.zero
  private var screenScale: CGFloat = 1

  // MARK: Positions

  /// Turns points of the Board into points of the window. The origin lies on a whole pixel of the
  /// screen, so an image at 100% stays sharp.
  public var transform: CGAffineTransform {
    CGAffineTransform(
      a: zoom, b: 0, c: 0, d: zoom, tx: (origin.x * screenScale).rounded() / screenScale,
      ty: (origin.y * screenScale).rounded() / screenScale)
  }

  /// What is at `point` of the window.
  public func boardPoint(at point: CGPoint) -> CGPoint { point.applying(transform.inverted()) }

  /// Where `point` of the Board is in the window.
  public func windowPoint(of point: CGPoint) -> CGPoint { point.applying(transform) }

  /// Where `rect` of the Board is in the window.
  public func windowRect(of rect: CGRect) -> CGRect { rect.applying(transform) }

  // MARK: Changes

  func hasRoom(_ room: CGSize, screenScale: CGFloat) -> Bool {
    self.room == room && self.screenScale == screenScale
  }

  mutating func setRoom(_ room: CGSize, screenScale: CGFloat) {
    self.room = room
    self.screenScale = screenScale
  }

  /// Shows all of `rect` in the middle, without enlarging it.
  mutating func show(_ rect: CGRect) {
    guard !rect.isEmpty else { return }
    zoom = Self.zoom(toShow: rect, in: room)
    origin = CGPoint(
      x: room.width / 2 - rect.midX * zoom, y: room.height / 2 - rect.midY * zoom)
    // Where the user sees it, or the first zoom from here would be a pixel off.
    origin = CGPoint(x: transform.tx, y: transform.ty)
    isFitted = false
  }

  /// Shows all of `page`, also when the window gets another size.
  mutating func fit(_ page: CGRect) {
    show(page)
    isFitted = true
  }

  /// `point` is in the window. What is under it stays under it.
  mutating func setZoom(_ new: CGFloat, around point: CGPoint, page: CGRect) {
    let new = EditorZoom.limited(new, smallest: Self.zoom(toShow: page, in: room))
    let growth = new / zoom
    origin = CGPoint(
      x: point.x - (point.x - origin.x) * growth, y: point.y - (point.y - origin.y) * growth)
    zoom = new
    isFitted = false
  }

  mutating func pan(by distance: CGVector) {
    origin.x += distance.dx
    origin.y += distance.dy
    isFitted = false
  }

  /// Brings some of `images` back into the window.
  mutating func keepInSight(_ images: CGRect) {
    origin.x = max(origin.x, Self.rest - images.maxX * zoom)
    origin.x = min(origin.x, room.width - Self.rest - images.minX * zoom)
    origin.y = max(origin.y, Self.rest - images.maxY * zoom)
    origin.y = min(origin.y, room.height - Self.rest - images.minY * zoom)
  }

  private static func zoom(toShow rect: CGRect, in room: CGSize) -> CGFloat {
    EditorZoom.whole(rect.size, in: room, margin: margin)
  }
}

/// What the user does with the view of the Board. An empty Board has nothing to look at closer, so
/// there nothing happens.
extension Board {
  /// The window says how much of the Board it has room for, in points, and how many pixels its
  /// screen has for each.
  public func windowHasRoom(for size: CGSize, screenScale: CGFloat) {
    // The next layout of the window after a drag says it again.
    guard !isDragging, !viewport.hasRoom(size, screenScale: screenScale) else { return }
    changeViewport { $0.setRoom(size, screenScale: screenScale) }
    followContent()
  }

  /// Shows everything again after a change, unless the user looks at a part. Then only an image has
  /// to stay in the window. Never call it during a drag: everything would move under the pointer.
  func followContent() {
    changeViewport {
      if $0.isFitted || content.images.isEmpty {
        $0.fit(page)
      } else {
        $0.keepInSight(content.bounds)
      }
    }
  }

  /// Whether the window shows all of the page.
  var isPageInWindow: Bool {
    CGRect(origin: .zero, size: viewport.room).contains(viewport.windowRect(of: page))
  }

  /// Changes the zoom. What is at `point` of the window, or else in its middle, stays there.
  public func zoom(_ change: ZoomChange, around point: CGPoint? = nil) {
    switch change {
    case .larger: setZoom(EditorZoom.step(above: viewport.zoom), around: point)
    case .smaller: setZoom(EditorZoom.step(below: viewport.zoom), around: point)
    case .exactly(let zoom): setZoom(zoom, around: point)
    case .fit: changeViewport { $0.fit(page) }
    }
  }

  private func setZoom(_ zoom: CGFloat, around point: CGPoint?) {
    guard !content.images.isEmpty else { return }
    changeViewport {
      let middle = CGPoint(x: $0.room.width / 2, y: $0.room.height / 2)
      $0.setZoom(zoom, around: point ?? middle, page: page)
      $0.keepInSight(content.bounds)
    }
  }

  /// Moves everything in the window.
  public func pan(by distance: CGVector) {
    guard !content.images.isEmpty else { return }
    changeViewport {
      $0.pan(by: distance)
      $0.keepInSight(content.bounds)
    }
  }

  /// Shows the image at `point` of the window as large as fits, up to 100%. When it is shown so
  /// already, or there is none, shows everything.
  public func showImage(at point: CGPoint) {
    let place = viewport.boardPoint(at: point)
    guard let image = content.image(at: place) else {
      return zoom(.fit)
    }
    let old = viewport
    changeViewport { $0.show(image.frame) }
    if viewport == old { zoom(.fit) }
  }

  private var page: CGRect { BoardScene.page(around: content.bounds) }

  /// The bars and the window only hear of what is new.
  private func changeViewport(_ change: (inout BoardViewport) -> Void) {
    var new = viewport
    change(&new)
    if new != viewport { viewport = new }
  }
}
