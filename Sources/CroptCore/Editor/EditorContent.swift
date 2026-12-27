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

  init(crop: CGRect) {
    self.crop = crop
  }

  /// The topmost Annotation at `point`, or `nil`. `tolerance` is how far a click may miss.
  public func annotation(at point: CGPoint, tolerance: CGFloat) -> (any Annotation)? {
    annotations.last { $0.contains(point, tolerance: tolerance) }
  }

  /// Whether both give the same Export. The crop's ratio alone changes no pixels.
  func looksSame(as other: EditorContent) -> Bool {
    crop == other.crop && hasSameAnnotations(as: other)
  }

  /// Whether the Annotations are the same, in the same order.
  public func hasSameAnnotations(as other: EditorContent) -> Bool {
    annotations.count == other.annotations.count
      && zip(annotations, other.annotations).allSatisfy { $0.isEqual(to: $1) }
  }

  /// Compares everything the user can undo.
  public static func == (one: EditorContent, other: EditorContent) -> Bool {
    one.looksSame(as: other) && one.cropRatio == other.cropRatio
  }
}
