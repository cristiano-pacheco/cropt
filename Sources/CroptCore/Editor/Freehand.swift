import CoreGraphics

/// An Annotation that follows the pointer. It gets moving, resizing and the eight handles from
/// here.
protocol Freehand: Annotation {
  /// Where the pointer went. There is at least one point.
  var points: [CGPoint] { get set }
  init(id: AnnotationID, points: [CGPoint], style: AnnotationStyle)
}

extension Freehand {
  var anchors: [CGPoint] {
    get { points }
    set { points = newValue }
  }

  private var stroke: FreehandStroke { FreehandStroke(points: points, width: style.thickness) }

  /// What the stroke itself covers.
  var strokeBounds: CGRect { stroke.bounds }
  var bounds: CGRect { strokeBounds }
  var selectionFrame: CGRect? { CGRect(around: points) }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    stroke.contains(point, tolerance: tolerance)
  }

  /// Paints the outline and the shadow of the visible part, if the style has them.
  func paintOutline(on canvas: AnnotationCanvas) {
    guard let outline = MarkOutline(ofLine: style, width: style.thickness) else { return }
    let context = canvas.context
    let visible = context.boundingBoxOfClipPath
    context.saveGState()
    defer { context.restoreGState() }
    outline.prepare(canvas)
    // One shadow for all of the stroke, or it would be darker where the paths overlap.
    context.beginTransparencyLayer(in: outline.bounds(around: stroke.bounds), auxiliaryInfo: nil)
    context.setLineWidth(style.thickness + 2 * outline.width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    for path in stroke.paths(near: outline.bounds(around: visible)) {
      context.addPath(path)
      context.strokePath()
    }
    context.endTransparencyLayer()
  }

  /// Paints the visible part of the stroke in `color`, which must be opaque: a long stroke is
  /// more than one path, and they overlap a little.
  func paint(_ color: AnnotationColor, in context: CGContext) {
    context.setStrokeColor(color.cgColor)
    context.setLineWidth(style.thickness)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    for path in stroke.paths(near: context.boundingBoxOfClipPath) {
      context.addPath(path)
      context.strokePath()
    }
  }

  mutating func move(by distance: CGVector) {
    points = points.map { CGPoint(x: $0.x + distance.dx, y: $0.y + distance.dy) }
  }

  var handles: [AnnotationHandle] {
    let box = CGRect(around: points)
    return BoxHandle.allCases.map { AnnotationHandle(.box($0), at: $0.position(on: box)) }
  }

  mutating func resize(with handle: AnnotationHandle.Kind, to point: CGPoint) {
    guard case .box(let handle) = handle else { return }
    stretch(to: handle.resizing(CGRect(around: points), to: point))
  }

  mutating func resizeEvenly(
    with handle: AnnotationHandle.Kind, to point: CGPoint, within area: CGRect?
  ) {
    let box = CGRect(around: points)
    guard case .box(let kind) = handle, box.width > 0, box.height > 0 else {
      return resize(with: handle, to: point)
    }
    stretch(to: kind.resizing(box, to: point, ratio: box.width / box.height, within: area))
  }

  private mutating func stretch(to new: CGRect) {
    let old = CGRect(around: points)
    // A straight stroke has no width or no height to stretch, so it stays where it is that way.
    points = points.map {
      CGPoint(
        x: old.width > 0 ? new.minX + ($0.x - old.minX) * new.width / old.width : $0.x,
        y: old.height > 0 ? new.minY + ($0.y - old.minY) * new.height / old.height : $0.y)
    }
  }
}

/// Collects where the pointer goes while the user draws by hand.
///
/// It selects nothing and never takes hold of a handle. The next stroke often starts near the last
/// one, as in handwriting, and a new colour is meant for the next stroke.
struct FreehandDrag<Kind: Freehand>: EditorDrag {
  private let press: EditorPress
  private var stroke: Kind
  /// The points that stay. The stroke has one more, which follows the pointer.
  private var kept: [CGPoint]
  private var start: DragStart
  /// Points closer than this only add the shaking of the hand. It is about 2 points on screen.
  private let spacing: CGFloat

  init(_ press: EditorPress) {
    self.press = press
    kept = [press.point.limited(to: press.content.crop)]
    stroke = Kind(id: AnnotationID(), points: kept, style: press.style)
    spacing = press.tolerance / 3
    // A click draws nothing, but the dot of an "i" is only a short drag.
    start = DragStart(tolerance: spacing)
  }

  mutating func content(at point: CGPoint) -> EditorContent {
    var content = press.content
    let isDrag = start.isDrag(over: press.distance(to: point))
    let point = point.limited(to: content.crop)
    if let last = kept.last, hypot(point.x - last.x, point.y - last.y) >= spacing {
      kept.append(point)
    }
    stroke.points = kept + [point]
    guard isDrag, stroke.strokeBounds.intersects(content.crop) else { return content }
    content.annotations.append(stroke)
    return content
  }
}

/// The smooth line through the points of a stroke.
///
/// A long stroke has thousands of points. It is handled in short pieces, so drawing or clicking on
/// a part of it costs only that part.
///
/// Many pieces together make one path. A path for each would paint the soft edge twice where two
/// meet, which shows as dots. One path for all would take much longer when a long stroke crosses
/// itself often.
private struct FreehandStroke {
  let points: [CGPoint]
  let width: CGFloat

  private static let pointsPerPiece = 64
  private static let pointsPerPath = 16 * pointsPerPiece

  var bounds: CGRect {
    // The curves never leave the box around their points.
    CGRect(around: points).insetBy(dx: -width / 2, dy: -width / 2)
  }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    let distance = width / 2 + tolerance
    return paths(near: CGRect(origin: point, size: .zero).insetBy(dx: -tolerance, dy: -tolerance))
      .contains { $0.isNear(point, distance: distance) }
  }

  /// The parts of the line that may touch `area`.
  func paths(near area: CGRect) -> [CGPath] {
    stride(from: 0, to: points.count, by: Self.pointsPerPath).compactMap { start in
      let path = CGMutablePath()
      let end = min(start + Self.pointsPerPath, points.count)
      for first in stride(from: start, to: end, by: Self.pointsPerPiece) {
        let turns = first..<min(first + Self.pointsPerPiece, end)
        if bounds(of: turns).intersects(area) { add(turns, to: path) }
      }
      return path.isEmpty ? nil : path
    }
  }

  private func bounds(of turns: Range<Int>) -> CGRect {
    // A piece reaches halfway to the points beside it.
    let reached = max(0, turns.lowerBound - 1)..<min(points.count, turns.upperBound + 1)
    return CGRect(around: points[reached]).insetBy(dx: -width / 2, dy: -width / 2)
  }

  /// Goes from halfway before the first turn to halfway after the last one. Each point bends the
  /// line towards itself, which leaves no corners.
  private func add(_ turns: Range<Int>, to path: CGMutablePath) {
    path.move(to: middle(before: turns.lowerBound))
    for index in turns {
      path.addQuadCurve(to: middle(before: index + 1), control: points[index])
    }
  }

  /// Halfway between a point and the one before it. The ends of the stroke are its first and its
  /// last point.
  private func middle(before index: Int) -> CGPoint {
    let one = points[max(0, index - 1)]
    let other = points[min(index, points.count - 1)]
    return CGPoint(x: (one.x + other.x) / 2, y: (one.y + other.y) / 2)
  }
}

extension CGRect {
  /// The smallest box around `points`, which must not be empty.
  fileprivate init(around points: some Collection<CGPoint>) {
    var low = CGPoint(x: CGFloat.infinity, y: .infinity)
    var high = CGPoint(x: -CGFloat.infinity, y: -.infinity)
    for point in points {
      low = CGPoint(x: min(low.x, point.x), y: min(low.y, point.y))
      high = CGPoint(x: max(high.x, point.x), y: max(high.y, point.y))
    }
    self.init(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
  }
}

extension EditorTool {
  /// Makes a tool that draws by hand.
  static func freehand<Kind: Freehand>(
    _ kind: Kind.Type, title: String, symbol: String, key: Character
  ) -> EditorTool {
    EditorTool(title: title, symbol: symbol, key: key, kind: kind) { FreehandDrag<Kind>($0) }
  }
}
