import CoreGraphics

/// What a dragged image caught hold of, for the window to draw. Never part of the Export.
public struct BoardSnap: Equatable, Sendable {
  /// From one point of the Board to another, level or upright.
  public struct Line: Equatable, Sendable {
    /// Where it starts.
    public let from: CGPoint
    /// Where it ends.
    public let to: CGPoint

    fileprivate var swapped: Self {
      Self(from: CGPoint(x: from.y, y: from.x), to: CGPoint(x: to.y, y: to.x))
    }
  }

  /// The edges and centres that it now shares with others.
  public fileprivate(set) var edges: [Line] = []
  /// Equal spaces and equal sizes.
  public fileprivate(set) var lengths: [Line] = []
  /// Where it caught hold on each axis, to notice a new hold.
  fileprivate var x: CGFloat?
  fileprivate var y: CGFloat?

  /// Nothing to draw.
  public init() {}

  func isNewHold(after old: Self) -> Bool {
    (x != nil && x != old.x) || (y != nil && y != old.y)
  }
}

/// Pulls a dragged image to its neighbours. It starts from where the pointer wants the image, never
/// from the last snapped place, so letting go of a snap costs only `reach`.
struct BoardSnapping {
  /// How near something has to be, in points on screen.
  private static let reachOnScreen: CGFloat = 6
  /// Two places closer than this are the same.
  private static let tolerance: CGFloat = 0.01

  /// The images to snap to.
  private let others: [CGRect]
  /// In points of the Board. `nil` turns snapping off.
  private let reach: CGFloat?

  static let off = Self(others: [], reach: nil)

  init(to others: [CGRect], zoom: CGFloat) {
    self.init(others: others, reach: Self.reachOnScreen / zoom)
  }

  private init(others: [CGRect], reach: CGFloat?) {
    self.others = others
    self.reach = reach
  }

  /// The same with the axes swapped, so one piece of code does rows and columns.
  private var swapped: Self { Self(others: others.map(\.swapped), reach: reach) }

  // MARK: Moving

  private struct Pull {
    let distance: CGFloat
    var spaces: [BoardSnap.Line] = []
  }

  /// Where an image goes that the pointer wants at `free`.
  func moving(_ free: CGRect) -> (origin: CGPoint, snap: BoardSnap) {
    let x = nearest(alignments(of: free) + spacing(of: free))
    let y = nearest(swapped.alignments(of: free.swapped) + swapped.spacing(of: free.swapped))
    // Without a snap on half points, which are whole pixels at 2x, so images stay sharp.
    let origin = CGPoint(
      x: x.map { free.minX + $0.distance } ?? (free.minX * 2).rounded() / 2,
      y: y.map { free.minY + $0.distance } ?? (free.minY * 2).rounded() / 2)
    let frame = CGRect(origin: origin, size: free.size)
    var snap = BoardSnap()
    if x != nil {
      snap.x = origin.x
      snap.edges += edges(through: frame)
      snap.lengths += equalSpaces(beside: frame)
    }
    if y != nil {
      snap.y = origin.y
      snap.edges += swapped.edges(through: frame.swapped).map(\.swapped)
      snap.lengths += swapped.equalSpaces(beside: frame.swapped).map(\.swapped)
    }
    return (origin, snap)
  }

  private func nearest(_ pulls: [Pull]) -> Pull? {
    guard let reach else { return nil }
    return pulls.filter { abs($0.distance) <= reach }.min { abs($0.distance) < abs($1.distance) }
  }

  /// Edges snap to edges and centres to centres. An edge on a centre is more often in the way.
  private func alignments(of free: CGRect) -> [Pull] {
    others.flatMap { other in
      [
        other.minX - free.minX, other.maxX - free.maxX, other.minX - free.maxX,
        other.maxX - free.minX, other.midX - free.midX,
      ].map { Pull(distance: $0) }
    }
  }

  /// Makes the space to a neighbour in the same row as wide as a space already in that row, or as
  /// the one new images get. Between two neighbours, it also finds the middle.
  private func spacing(of free: CGRect) -> [Pull] {
    guard let reach else { return [] }
    let row = others.filter { $0.maxY > free.minY && $0.minY < free.maxY }
      .sorted { $0.minX < $1.minX }
    let left = row.filter { $0.midX < free.midX && $0.maxX <= free.minX + reach }
      .max { $0.maxX < $1.maxX }
    let right = row.filter { $0.midX > free.midX && $0.minX >= free.maxX - reach }
      .min { $0.minX < $1.minX }

    /// Halfway up what the two have in common.
    func space(_ from: CGFloat, _ to: CGFloat, between one: CGRect, _ other: CGRect)
      -> BoardSnap.Line
    {
      let y = (max(one.minY, other.minY) + min(one.maxY, other.maxY)) / 2
      return .init(from: CGPoint(x: from, y: y), to: CGPoint(x: to, y: y))
    }

    var known: [(length: CGFloat, lines: [BoardSnap.Line])] = [(BoardPlacement.gap, [])]
    for (one, next) in zip(row, row.dropFirst()) where next.minX > one.maxX {
      known.append((next.minX - one.maxX, [space(one.maxX, next.minX, between: one, next)]))
    }
    var pulls: [Pull] = []
    for (length, lines) in known {
      if let left {
        let place = left.maxX + length
        pulls.append(
          Pull(
            distance: place - free.minX,
            spaces: [space(left.maxX, place, between: left, free)] + lines))
      }
      if let right {
        let place = right.minX - length
        pulls.append(
          Pull(
            distance: place - free.maxX,
            spaces: [space(place, right.minX, between: free, right)] + lines))
      }
    }
    if let left, let right, right.minX - left.maxX > free.width {
      let x = (left.maxX + right.minX - free.width) / 2
      pulls.append(
        Pull(
          distance: x - free.minX,
          spaces: [
            space(left.maxX, x, between: left, free),
            space(x + free.width, right.minX, between: free, right),
          ]))
    }
    return pulls
  }

  /// The equal spaces around `frame` where it is now: as many as one snap can explain.
  private func equalSpaces(beside frame: CGRect) -> [BoardSnap.Line] {
    spacing(of: frame).filter { abs($0.distance) < Self.tolerance }.map(\.spaces)
      .max { $0.count < $1.count } ?? []
  }

  /// The upright lines that `frame` now shares with others, each as long as all it connects.
  private func edges(through frame: CGRect) -> [BoardSnap.Line] {
    [(frame.minX, false), (frame.maxX, false), (frame.midX, true)].compactMap { x, isMiddle in
      let touching = others.filter { other in
        (isMiddle ? [other.midX] : [other.minX, other.maxX])
          .contains { abs($0 - x) < Self.tolerance }
      }
      guard !touching.isEmpty else { return nil }
      let all = touching.reduce(frame) { $0.union($1) }
      return .init(from: CGPoint(x: x, y: all.minY), to: CGPoint(x: x, y: all.maxY))
    }
  }

  // MARK: Resizing

  /// Neither side of an image gets shorter than this, in points of the Board, or nobody could take
  /// hold of it again.
  private static let leastSide: CGFloat = 24

  /// The frame with `corner` at `pointer`, the opposite corner where it was in `start`, and the
  /// proportions of `natural`. In a tidy layout the places follow from the sizes, so there it only
  /// snaps to sizes.
  func resizing(
    _ start: CGRect, corner: BoxHandle, to pointer: CGPoint, natural: CGSize, isTidy: Bool
  ) -> (frame: CGRect, snap: BoardSnap) {
    let anchor = CGPoint(
      x: corner.horizontal > 0 ? start.minX : start.maxX,
      y: corner.vertical > 0 ? start.minY : start.maxY)
    let ratio = natural.height / natural.width
    // The pointer on the diagonal, so no axis is stronger than the other.
    let along =
      (pointer.x - anchor.x) * corner.horizontal + (pointer.y - anchor.y) * corner.vertical * ratio
    // One that was smaller from the start must not leap to a larger size.
    let smallest = min(Self.leastSide * max(1, 1 / ratio), start.width)
    let free = max(along / (1 + ratio * ratio), smallest)

    var widths = [natural.width] + others.map(\.width)
    var heights = others.map(\.height)
    if !isTidy {
      widths += others.flatMap { [$0.minX, $0.maxX] }.map { ($0 - anchor.x) * corner.horizontal }
      heights += others.flatMap { [$0.minY, $0.maxY] }.map { ($0 - anchor.y) * corner.vertical }
    }
    let pulls =
      widths.map { (width: $0, distance: abs($0 - free)) }
      + heights.map { (width: $0 / ratio, distance: abs($0 - free * ratio)) }
    let best = reach.flatMap { reach in
      pulls.filter { $0.distance <= reach && $0.width >= smallest }
        .min { $0.distance < $1.distance }
    }
    let width = best?.width ?? max(free.rounded(), smallest)
    let size = CGSize(width: width, height: width * ratio)
    let frame = CGRect(
      x: corner.horizontal > 0 ? anchor.x : anchor.x - size.width,
      y: corner.vertical > 0 ? anchor.y : anchor.y - size.height, width: size.width,
      height: size.height)
    var snap = BoardSnap()
    guard best != nil else { return (frame, snap) }
    snap.x = width
    if !isTidy {
      snap.edges = edges(through: frame) + swapped.edges(through: frame.swapped).map(\.swapped)
    }
    return (frame, snap)
  }

  /// Shows which of `others` has the same width or height as `frame`: the nearest one, measured the
  /// same way.
  static func addSameSizes(as frame: CGRect, among others: [CGRect], to snap: inout BoardSnap) {
    guard snap.x != nil else { return }
    snap.lengths =
      sameWidths(as: frame, among: others)
      + sameWidths(as: frame.swapped, among: others.map(\.swapped)).map(\.swapped)
  }

  private static func sameWidths(as frame: CGRect, among others: [CGRect]) -> [BoardSnap.Line] {
    func distance(_ other: CGRect) -> CGFloat {
      hypot(other.midX - frame.midX, other.midY - frame.midY)
    }
    let same = others.filter { abs($0.width - frame.width) < tolerance }
      .min { distance($0) < distance($1) }
    guard let same else { return [] }
    return [frame, same].map {
      .init(from: CGPoint(x: $0.minX, y: $0.midY), to: CGPoint(x: $0.maxX, y: $0.midY))
    }
  }
}

extension CGRect {
  fileprivate var swapped: CGRect { CGRect(x: minY, y: minX, width: height, height: width) }
}
