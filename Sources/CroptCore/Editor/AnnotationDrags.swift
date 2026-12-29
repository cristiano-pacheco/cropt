import CoreGraphics

/// What the pointer can take hold of on an Annotation.
public enum AnnotationPart: Equatable, Sendable {
  /// A place to resize it from.
  case handle(AnnotationHandle.Kind)
  /// The Annotation itself, which moves as a whole.
  case body
}

/// An Annotation that one drag draws, from one corner or end to the other.
protocol DrawnByDragging: Annotation {
  /// The handle that follows the pointer while the user draws.
  static var drawingHandle: AnnotationHandle.Kind { get }
  /// The area the user draws. Nothing is added when all of it is outside the crop.
  var drawnArea: CGRect { get }
  /// Starts a new one where the user pressed.
  init(at point: CGPoint, style: AnnotationStyle)
}

extension DrawnByDragging {
  /// For most kinds, all they draw.
  var drawnArea: CGRect { bounds }
}

/// Draws a new Annotation.
struct DrawingDrag<Kind: DrawnByDragging>: EditorDrag {
  private let press: EditorPress
  private let new: Kind
  private var start: DragStart

  init(_ press: EditorPress) {
    self.press = press
    new = Kind(at: press.point.limited(to: press.content.crop), style: press.style)
    // A click with a shaky hand must not draw anything.
    start = DragStart(tolerance: press.tolerance)
  }

  var selection: AnnotationID? { new.id }

  mutating func content(at point: CGPoint) -> EditorContent { content(at: point, with: []) }

  mutating func content(at point: CGPoint, with modifiers: DragModifiers) -> EditorContent {
    var content = press.content
    guard start.isDrag(over: press.distance(to: point)) else { return content }
    var annotation = new
    // Both ends stay in what the user sees, so every handle is within reach.
    if modifiers.contains(.shift) {
      annotation.resizeEvenly(with: Kind.drawingHandle, to: point, within: content.crop)
    } else {
      annotation.resize(with: Kind.drawingHandle, to: point.limited(to: content.crop))
    }
    guard annotation.drawnArea.intersects(content.crop) else { return content }
    content.annotations.append(annotation)
    return content
  }
}

/// Moves or resizes an Annotation that is already there.
struct SelectionDrag: EditorDrag {
  private let press: EditorPress
  private let original: any Annotation
  private let handle: AnnotationHandle?
  private var start: DragStart
  /// Takes the place of the original in the hand of the user while ⌥ is held.
  private let copyID = AnnotationID()
  private var isCopying = false
  /// Whether it was more than a click.
  private(set) var hasMoved = false

  /// Takes hold of the topmost Annotation under the pointer, or of a handle of the selected one.
  /// Returns `nil` when there is neither.
  init?(_ press: EditorPress) {
    guard let hit = press.hit else { return nil }
    self.init(press, original: hit.annotation, handle: hit.handle)
  }

  /// Takes hold only of the selected Annotation, or of a handle of it. So a drawing tool can correct
  /// what was just drawn, and draws everywhere else.
  init?(selectedAt press: EditorPress) {
    guard let hit = press.selectedHit else { return nil }
    self.init(press, original: hit.annotation, handle: hit.handle)
  }

  private init(_ press: EditorPress, original: any Annotation, handle: AnnotationHandle?) {
    self.press = press
    self.original = original
    self.handle = handle
    // Smaller than for drawing: small corrections are common, but a click must not move anything.
    start = DragStart(tolerance: press.tolerance / 3)
  }

  /// Whether it holds a handle.
  var isResizing: Bool { handle != nil }

  var selection: AnnotationID? { isCopying ? copyID : original.id }

  mutating func content(at point: CGPoint) -> EditorContent { content(at: point, with: []) }

  mutating func content(at point: CGPoint, with modifiers: DragModifiers) -> EditorContent {
    var content = press.content
    var distance = press.distance(to: point)
    guard start.isDrag(over: distance) else { return content }
    hasMoved = true
    var annotation = original
    if let handle {
      // Follows the distance, not the pointer itself, so the edge does not jump at the start.
      let end = CGPoint(x: handle.position.x + distance.dx, y: handle.position.y + distance.dy)
      if modifiers.contains(.shift) {
        annotation.resizeEvenly(with: handle.kind, to: end, within: nil)
      } else {
        annotation.resize(with: handle.kind, to: end)
      }
      // About 4 points on screen.
      if handle.kind == .middle { annotation.settle(within: press.tolerance * 0.6) }
    } else {
      if modifiers.contains(.shift) {
        if abs(distance.dx) > abs(distance.dy) { distance.dy = 0 } else { distance.dx = 0 }
      }
      annotation.move(by: distance, keepingMiddleIn: content.crop)
      isCopying = modifiers.contains(.option)
      if isCopying {
        annotation.id = copyID
        content.annotations.append(annotation)
        return content
      }
    }
    content.replace(with: annotation)
    return content
  }
}

extension EditorPress {
  fileprivate var hit: (annotation: any Annotation, handle: AnnotationHandle?)? {
    content.hit(at: point, tolerance: tolerance, selected: selected, topmost: topmost)
  }

  fileprivate var selectedHit: (annotation: any Annotation, handle: AnnotationHandle?)? {
    content.hit(
      at: point, tolerance: tolerance, selected: selected, onlySelected: true, topmost: topmost)
  }
}

extension EditorContent {
  /// What the select tool takes hold of at `point`: a handle of the selected Annotation, or else
  /// the topmost Annotation as a whole. A drawing tool takes hold of `onlySelected`.
  func hit(
    at point: CGPoint, tolerance: CGFloat, selected: (any Annotation)?, onlySelected: Bool = false,
    topmost: (any Annotation)?
  ) -> (annotation: any Annotation, handle: AnnotationHandle?)? {
    let reach = tolerance * ImageEditing.handleReach / ImageEditing.pointerTolerance
    if let selected, let handle = selected.handle(at: point, tolerance: reach) {
      return (selected, handle)
    }
    if onlySelected {
      guard let selected, crop.contains(point), selected.contains(point, tolerance: tolerance)
      else { return nil }
      return (selected, nil)
    }
    return topmost.map { ($0, nil) }
  }
}

/// Tells a drag from a click. Once the pointer has gone far enough, it may also come back.
struct DragStart {
  private let tolerance: CGFloat
  private var hasStarted = false

  init(tolerance: CGFloat) {
    self.tolerance = tolerance
  }

  mutating func isDrag(over distance: CGVector) -> Bool {
    if hypot(distance.dx, distance.dy) > tolerance { hasStarted = true }
    return hasStarted
  }
}

extension CGPoint {
  /// The nearest point in `area`, or on its edge.
  func limited(to area: CGRect) -> CGPoint {
    CGPoint(x: min(max(x, area.minX), area.maxX), y: min(max(y, area.minY), area.maxY))
  }
}

extension Annotation {
  /// Moves it by whole pixels. Its middle stays in `area`, or it could not be taken hold of again.
  /// When a crop left it outside, it can stay where it is.
  mutating func move(by distance: CGVector, keepingMiddleIn area: CGRect) {
    let middle = middle
    let area = area.union(CGRect(origin: middle, size: .zero))
    let end = CGPoint(x: middle.x + distance.dx, y: middle.y + distance.dy).limited(to: area)
    move(by: CGVector(dx: (end.x - middle.x).rounded(), dy: (end.y - middle.y).rounded()))
  }

  /// A copy a little to the right and below, or on the other side where there is no room in `area`.
  func copy(offsetBy offset: CGFloat, in area: CGRect) -> any Annotation {
    var copy = self
    copy.id = AnnotationID()
    let middle = middle
    copy.move(
      by: CGVector(
        dx: middle.x + offset <= area.maxX ? offset : -offset,
        dy: middle.y + offset <= area.maxY ? offset : -offset), keepingMiddleIn: area)
    return copy
  }

  /// The middle of its handles, or of its bounds when it has none.
  fileprivate var middle: CGPoint {
    let positions = handles.map(\.position)
    guard !positions.isEmpty else { return CGPoint(x: bounds.midX, y: bounds.midY) }
    let count = CGFloat(positions.count)
    return CGPoint(
      x: positions.reduce(0) { $0 + $1.x } / count, y: positions.reduce(0) { $0 + $1.y } / count)
  }

  /// The handles with room between them. The middle one of a short line would lie on its ends.
  public func handles(tolerance: CGFloat) -> [AnnotationHandle] {
    let handles = handles
    return handles.filter { handle in
      handle.kind != .middle
        || handles.allSatisfy {
          $0.kind == .middle
            || hypot(
              $0.position.x - handle.position.x, $0.position.y - handle.position.y) > 2 * tolerance
        }
    }
  }

  /// The handle at `point`, or `nil`. In the middle of a small Annotation there is none, although
  /// its handles are near, so that the user can still move it.
  func handle(at point: CGPoint, tolerance: CGFloat) -> AnnotationHandle? {
    func distance(to other: CGPoint) -> CGFloat { hypot(point.x - other.x, point.y - other.y) }
    let handles = handles(tolerance: tolerance)
    guard let nearest = handles.min(by: { distance(to: $0.position) < distance(to: $1.position) })
    else { return nil }
    let gap = distance(to: nearest.position)
    guard gap <= tolerance else { return nil }
    return nearest.kind == .middle || gap < distance(to: middle) ? nearest : nil
  }
}
