import CoreGraphics
import Foundation

/// Tells one Annotation from another, also after it was changed.
public struct AnnotationID: Hashable, Sendable {
  private let value = UUID()

  /// Makes a new one, different from all others.
  public init() {}
}

/// An object placed over an image, such as a Capture in the Editor.
///
/// Each kind is a `struct` in its own file. All positions are in pixels of the original image,
/// measured from its top left corner, so an Annotation stays in place when the crop changes.
public protocol Annotation: Equatable, Sendable {
  /// Stays the same when the user changes the Annotation. A copy gets another one.
  var id: AnnotationID { get set }
  /// Contains everything `draw` draws. Outside it, `draw` may not even be called. A kind that
  /// changes the whole image, such as a Spotlight, gives `.infinite`.
  var bounds: CGRect { get }
  /// Whether a click at `point` hits it. `tolerance` is how far a click may miss, in pixels.
  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool
  /// Whether the user can see others through it. A click then takes what is beneath it first.
  var isSeeThrough: Bool { get }
  /// Whether it is there to hide what is beneath it. No trace of that may then show, also when the
  /// image is drawn smaller or larger.
  var hidesBeneath: Bool { get }
  /// Whether nothing of it may be seen outside its image on the Board. That holds for what only
  /// changes how the image looks.
  var staysInImage: Bool { get }

  /// Draws it. The Editor's window and the Export both use this, at any zoom.
  func draw(on canvas: AnnotationCanvas)

  /// What the toolbar offers for this kind.
  static var controls: StyleControls { get }
  /// The size of a new one at the step Medium, as a multiple of `MarkScale.unit`, which follows the
  /// size of the image.
  static var usualSize: CGFloat { get }
  /// The colour of a new one, for a kind that does not start with the colour of the settings. A
  /// highlighter is yellow even when arrows are red.
  static var ownColor: AnnotationColor? { get }
  /// Whether a new colour for another kind is also meant for this one, and the other way round.
  static var sharesColor: Bool { get }
  /// How it looks. The toolbar changes only what `controls` offers.
  var style: AnnotationStyle { get set }

  /// The points that say where it is. Setting as many others puts it there. The Board moves an
  /// Annotation with its image this way, and enlarges `style.thickness` itself.
  var anchors: [CGPoint] { get set }

  /// Moves it as a whole. `distance` is in whole pixels.
  mutating func move(by distance: CGVector)
  /// One in `box`, for the toolbar to show what a style looks like. `nil` when a drawing that small
  /// would not explain it.
  static func example(in box: CGRect, style: AnnotationStyle) -> (any Annotation)?
  /// Where the user can resize it.
  var handles: [AnnotationHandle] { get }
  /// Resizes it so that the handle of this kind is at `point`.
  mutating func resize(with handle: AnnotationHandle.Kind, to point: CGPoint)
  /// The same while the user holds ⇧: a line turns in steps of 45°, and a box keeps its proportions,
  /// or gets equal sides when it is new. What is drawn stays in `area`, if there is one.
  mutating func resizeEvenly(
    with handle: AnnotationHandle.Kind, to point: CGPoint, within area: CGRect?)
  /// Called after the middle handle was dragged. Straightens what is bent by at most `distance`.
  mutating func settle(within distance: CGFloat)
  /// The frame to show around it while it is selected, or `nil` when its handles are enough.
  var selectionFrame: CGRect? { get }
}

/// A place from which the user can resize an Annotation.
public struct AnnotationHandle: Equatable, Sendable {
  /// Tells the handles of one Annotation apart.
  public enum Kind: Equatable, Sendable {
    /// A corner or an edge of a box.
    case box(BoxHandle)
    /// One of the points that make the Annotation, such as the end of a line.
    case point(Int)
    /// The point halfway along a line, which bends it.
    case middle
  }

  /// Which one it is.
  public let kind: Kind
  /// Where it is, in pixels of the original image.
  public let position: CGPoint

  /// Describes a handle.
  init(_ kind: Kind, at position: CGPoint) {
    self.kind = kind
    self.position = position
  }
}

extension Annotation {
  /// Most kinds need no example.
  public static func example(in box: CGRect, style: AnnotationStyle) -> (any Annotation)? { nil }
  /// The thickness of most lines.
  public static var usualSize: CGFloat { 0.6 }
  /// Most kinds start with the colour of the settings.
  public static var ownColor: AnnotationColor? { nil }
  /// Most kinds share one colour.
  public static var sharesColor: Bool { ownColor == nil }
  /// Some kinds always keep their proportions.
  public mutating func resizeEvenly(
    with handle: AnnotationHandle.Kind, to point: CGPoint, within area: CGRect?
  ) {
    resize(with: handle, to: point)
  }
  /// Most kinds cannot be bent.
  public mutating func settle(within distance: CGFloat) {}
  /// Most kinds cover what is beneath them.
  public var isSeeThrough: Bool { false }
  /// Most kinds only point at something.
  public var hidesBeneath: Bool { false }
  /// What hides the image has nothing to do beside it.
  public var staysInImage: Bool { hidesBeneath }

  /// Most kinds show all they draw in their frame.
  public var selectionFrame: CGRect? { bounds }
}

extension Annotation {
  /// Compares two Annotations that may be of different kinds.
  func isEqual(to other: any Annotation) -> Bool {
    (other as? Self) == self
  }
}

/// Where an Annotation draws, and what it can know about the rest of the image.
public struct AnnotationCanvas {
  /// Draw here. One unit is one pixel of the original image, and y grows downwards. Changes to its
  /// state, such as the colour, are undone before the next Annotation.
  public let context: CGContext
  /// The whole original image.
  public let imageBounds: CGRect
  /// Every Annotation, from bottom to top, including the one being drawn.
  public let annotations: [any Annotation]
  /// See `EditorContent.counterNumbers`.
  let counterNumbers: [AnnotationID: Int]
  /// All that a Redaction may know about what it hides.
  let redactions: RedactionColors
  let makePixelsBeneath: (CGRect) -> CGImage?

  /// What the image looks like beneath this Annotation, with the Annotations below it.
  ///
  /// It has the full resolution of the original image whatever the zoom, so what is made from it is
  /// the same on screen and in the Export. Covers `area` widened to whole pixels and cut at the
  /// edges of the image, which is `pixelArea(of:)`.
  public func pixelsBeneath(in area: CGRect) -> CGImage? {
    makePixelsBeneath(pixelArea(of: area))
  }

  /// The whole pixels of the image that `area` touches.
  public func pixelArea(of area: CGRect) -> CGRect {
    area.intersection(imageBounds).integral
  }

  /// Draws `image` upright in `area`. `CGContext` alone would draw it upside down here.
  public func draw(_ image: CGImage, in area: CGRect) {
    context.drawUpright(image, in: area)
  }
}
