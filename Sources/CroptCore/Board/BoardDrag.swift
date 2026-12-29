import CoreGraphics

/// One press of the pointer on the Board, until it goes up. All points are in points of the Board.
struct BoardDrag {
  enum Kind {
    /// Draws an area that chooses images, added to those chosen `before`.
    case select(before: Set<BoardImage.ID>)
    /// Moves images from the places in `start`. A click alone chooses `clicked`.
    case move(start: [BoardImage.ID: CGRect], clicked: BoardImage.ID?)
    /// Resizes an image from where it is in `start`.
    case resize(BoardImage.ID, start: CGRect, corner: BoxHandle)
  }

  /// How far the pointer has to go to drag, in points on screen. A hand that shakes during a click
  /// must not move anything.
  private static let leastDistance: CGFloat = 3
  /// How far the pointer has to go on after the others made room, before they do it again. A hand
  /// that shakes must not send them back.
  private static let leastMove: CGFloat = 8

  let kind: Kind
  /// What `cancelDrag` brings back.
  let before: BoardContent
  let selection: Set<BoardImage.ID>
  private let start: CGPoint
  private var point: CGPoint
  /// Whether the pointer went far enough to be a drag and not a click.
  private(set) var isMoving = false
  /// Where the pointer was when the others last made room.
  var lastMove: CGPoint?
  /// What the image has caught hold of now.
  var snap = BoardSnap()

  init(
    _ kind: Kind, from start: CGPoint, content: BoardContent, selection: Set<BoardImage.ID>
  ) {
    self.kind = kind
    self.start = start
    point = start
    before = content
    self.selection = selection
  }

  var distance: CGVector { CGVector(dx: point.x - start.x, dy: point.y - start.y) }

  /// Follows the pointer. Returns whether it is a drag by now.
  mutating func follow(_ point: CGPoint, zoom: CGFloat) -> Bool {
    self.point = point
    if hypot(distance.dx, distance.dy) * zoom >= Self.leastDistance { isMoving = true }
    return isMoving
  }

  func isWorthMoving(zoom: CGFloat) -> Bool {
    guard let lastMove else { return true }
    return hypot(point.x - lastMove.x, point.y - lastMove.y) * zoom >= Self.leastMove
  }

  /// The image that the pointer resizes.
  var resized: BoardImage.ID? {
    guard isMoving, case .resize(let id, _, _) = kind else { return nil }
    return id
  }

  /// The images that the pointer moves in Free.
  var held: Set<BoardImage.ID> {
    guard isMoving, !before.layout.isTidy, case .move(let start, _) = kind else { return [] }
    return Set(start.keys)
  }

  /// The images that the pointer holds over a tidy layout, and where they are.
  var lifted: [BoardImage.ID: CGRect] {
    guard isMoving, before.layout.isTidy, case .move(let start, _) = kind else { return [:] }
    return start.mapValues { $0.offsetBy(dx: distance.dx, dy: distance.dy) }
  }

  var marquee: CGRect? {
    guard isMoving, case .select = kind else { return nil }
    return CGRect(
      x: min(start.x, point.x), y: min(start.y, point.y), width: abs(distance.dx),
      height: abs(distance.dy))
  }
}
