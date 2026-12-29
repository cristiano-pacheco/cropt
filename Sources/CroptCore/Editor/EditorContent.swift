import CoreGraphics

/// Everything the user can change in the Editor, and undo.
///
/// It is a value: undo keeps earlier copies, so a new kind of Annotation needs no undo code.
public struct EditorContent: Equatable, Sendable {
  /// The part of the original image that is kept, in whole pixels from its top left corner.
  public internal(set) var crop: CGRect
  /// The proportions the crop has to keep.
  public internal(set) var cropRatio = CropRatio.free
  /// The Annotations, from bottom to top.
  public var annotations: [any Annotation] = []
  /// The numbers of the Counters where there are others that this content does not have, as on the
  /// Board. A Counter that is not here gets its place among those of `annotations`.
  var counterNumbers: [AnnotationID: Int] = [:]

  init(crop: CGRect) {
    self.crop = crop
  }

  /// Whether some of `annotation` is inside the crop. The rest of the image is not there for the
  /// user, so nothing happens to an Annotation that lies only there.
  func shows(_ annotation: any Annotation) -> Bool {
    let area = (annotation as? any DrawnByDragging)?.drawnArea ?? annotation.bounds
    return area.intersects(crop)
  }

  /// The topmost visible Annotation at `point`, or `nil`. One that others can be seen through comes last,
  /// or a Spotlight would keep the user from what it lights. `tolerance` is how far a click may
  /// miss.
  public func annotation(at point: CGPoint, tolerance: CGFloat) -> (any Annotation)? {
    guard crop.contains(point) else { return nil }
    let hits = annotations.filter { shows($0) && $0.contains(point, tolerance: tolerance) }
    return hits.last { !$0.isSeeThrough } ?? hits.last
  }

  /// The Annotation with this `id`, or `nil` when it is not there.
  func annotation(_ id: AnnotationID?) -> (any Annotation)? {
    annotations.first { $0.id == id }
  }

  /// Puts `annotation` in the place of the one with the same `id`.
  mutating func replace(with annotation: any Annotation) {
    guard let index = annotations.firstIndex(where: { $0.id == annotation.id }) else { return }
    annotations[index] = annotation
  }

  /// Whether both give the same Export. The crop's ratio alone changes no pixels.
  func looksSame(as other: EditorContent) -> Bool {
    crop == other.crop && hasSameAnnotations(as: other) && counterNumbers == other.counterNumbers
  }

  /// Whether the Annotations are the same, in the same order.
  public func hasSameAnnotations(as other: EditorContent) -> Bool {
    annotations.isEqual(to: other.annotations)
  }

  /// Compares everything the user can undo.
  public static func == (one: EditorContent, other: EditorContent) -> Bool {
    one.looksSame(as: other) && one.cropRatio == other.cropRatio
  }
}

extension [any Annotation] {
  /// Whether both have the same Annotations, in the same order.
  func isEqual(to other: [any Annotation]) -> Bool {
    count == other.count && zip(self, other).allSatisfy { $0.isEqual(to: $1) }
  }
}
