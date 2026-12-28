import CoreGraphics

/// Where a dragged crop caught hold of something, in pixels of the image. The window draws a line
/// there.
public struct CropSnap: Equatable, Sendable {
  /// The vertical line, or `nil`.
  public internal(set) var x: CGFloat?
  /// The horizontal line, or `nil`.
  public internal(set) var y: CGFloat?
}

/// Pulls the edges of a crop to the edges and the middle of the image, and to straight edges in it.
struct CropSnapping {
  /// How close is close enough, in points.
  private static let reach: CGFloat = 6
  /// Shorter sides, in points, see too little of the image to tell an edge from a letter.
  private static let shortestSide: CGFloat = 20

  let levels: ImageLevels
  /// One point on screen, in pixels of the image.
  let pointLength: CGFloat

  private var reach: CGFloat { Self.reach * pointLength }

  /// Resizes `crop` like `geometry`, with the dragged edges where they snap.
  func resizing(
    _ crop: CGRect, with handle: BoxHandle, to point: CGPoint, in geometry: CropGeometry
  ) -> (crop: CGRect, snap: CropSnap) {
    let free = geometry.resizing(crop, with: handle, to: point)
    let anchor = CGPoint(
      x: crop.midX - handle.horizontal * crop.width / 2,
      y: crop.midY - handle.vertical * crop.height / 2)
    var target = CGPoint(
      x: min(max(point.x, 0), geometry.image.width), y: min(max(point.y, 0), geometry.image.height))
    var snap = CropSnap()
    var (movesX, movesY) = (handle.horizontal != 0, handle.vertical != 0)
    if let ratio = geometry.ratio, movesX, movesY {
      // Only one of the two edges is where the pointer is. The other follows the ratio.
      movesX = abs(target.x - anchor.x) >= abs(target.y - anchor.y) * ratio
      movesY = !movesX
    }
    if movesX {
      snap.x = place(near: target.x, isVertical: true, along: free.minY..<free.maxY)
      target.x = snap.x ?? target.x
    }
    if movesY {
      snap.y = place(near: target.y, isVertical: false, along: free.minX..<free.maxX)
      target.y = snap.y ?? target.y
    }
    if geometry.ratio != nil {
      // The edge that snapped decides, so the other one asks for less than it did.
      if snap.x != nil { target.y = anchor.y + (target.y - anchor.y) / 2 }
      if snap.y != nil { target.x = anchor.x + (target.x - anchor.x) / 2 }
    }
    guard snap != CropSnap() else { return (free, snap) }

    let result = geometry.resizing(crop, with: handle, to: target)
    // With a ratio the image may have no room for it.
    if let x = snap.x, result.minX != x, result.maxX != x { return (free, CropSnap()) }
    if let y = snap.y, result.minY != y, result.maxY != y { return (free, CropSnap()) }
    return (result, snap)
  }

  /// Moves `crop` like `geometry`, and snaps it to the image only: its content moves past all the
  /// time.
  func moving(
    _ crop: CGRect, by distance: CGVector, in geometry: CropGeometry
  ) -> (crop: CGRect, snap: CropSnap) {
    let free = geometry.moving(crop, by: distance)
    let x = shift(of: free.minX, free.maxX, in: geometry.image.width)
    let y = shift(of: free.minY, free.maxY, in: geometry.image.height)
    let snapped = geometry.moving(free, by: CGVector(dx: x?.distance ?? 0, dy: y?.distance ?? 0))
    return (snapped, CropSnap(x: x?.line, y: y?.line))
  }

  /// How far a crop from `low` to `high` has to move to touch an edge of the image or lie in its
  /// middle, and where the line is.
  private func shift(
    of low: CGFloat, _ high: CGFloat, in length: CGFloat
  ) -> (distance: CGFloat, line: CGFloat)? {
    let ways = [
      (0 - low, 0), (length - high, length), ((length - low - high) / 2, length / 2),
    ]
    return ways.filter { abs($0.0) <= reach }.min { abs($0.0) < abs($1.0) }
  }

  /// Where an edge at `value` snaps to, or `nil`. The image comes before its middle, and that
  /// before what it shows. `side` is the crop's length along the edge.
  private func place(near value: CGFloat, isVertical: Bool, along side: Range<CGFloat>) -> CGFloat?
  {
    let length = isVertical ? levels.size.width : levels.size.height
    let isNear = { (place: CGFloat) in abs(place - value) <= reach }
    if let edge = [0, length].first(where: isNear) { return edge }
    let middle = (length / 2).rounded()
    if isNear(middle) { return middle }
    guard side.upperBound - side.lowerBound >= Self.shortestSide * pointLength else { return nil }
    return levels.straightEdge(near: value, within: reach, isVertical: isVertical, along: side)
  }
}

extension ImageLevels {
  /// How many places along an edge are looked at.
  private static let samples = 512
  /// How much the brightness has to change there, from 0 to 255.
  private static let change = 12
  /// At how many of the places it has to.
  private static let share = 0.6
  /// An edge with smooth sides can be a few pixels wide. Wider, it is a gradient.
  private static let widestEdge = 3

  /// The place within `reach` of `value` where the brightness changes in the same direction along
  /// most of `side`, or `nil`. In a straight edge it does, but not in noise or in letters.
  func straightEdge(
    near value: CGFloat, within reach: CGFloat, isVertical: Bool, along side: Range<CGFloat>
  ) -> CGFloat? {
    let length = isVertical ? size.width : size.height
    let first = max(1, Int((value - reach).rounded(.up)))
    let last = min(Int(length) - 1, Int((value + reach).rounded(.down)))
    guard first <= last else { return nil }
    // One more on each side, to see how wide a change at the end of the reach is.
    let low = max(0, first - 1 - Self.widestEdge)
    let high = min(Int(length), last + 1 + Self.widestEdge)
    guard
      let lines = brightness(
        of: low..<high, isVertical: isVertical, along: side, samples: Self.samples)
    else { return nil }

    // The share of places that change between each line and the one before it.
    let shares = zip(lines.dropFirst(), lines).map { line, previous in
      var (brighter, darker) = (0, 0)
      for (new, old) in zip(line, previous) {
        let change = Int(new) - Int(old)
        if change >= Self.change { brighter += 1 } else if change <= -Self.change { darker += 1 }
      }
      return Double(max(brighter, darker)) / Double(line.count)
    }
    var best: (place: Int, share: Double)?
    var start = 0
    while start < shares.count {
      guard shares[start] >= Self.share else {
        start += 1
        continue
      }
      let end = shares[start...].firstIndex { $0 < Self.share } ?? shares.count
      defer { start = end }
      guard end - start <= Self.widestEdge else { continue }
      for index in start..<end {
        let place = low + 1 + index
        guard (first...last).contains(place) else { continue }
        let distance = abs(CGFloat(place) - value)
        if let best,
          (best.share, -abs(CGFloat(best.place) - value)) >= (shares[index], -distance)
        {
          continue
        }
        best = (place, shares[index])
      }
    }
    return best.map { CGFloat($0.place) }
  }
}
