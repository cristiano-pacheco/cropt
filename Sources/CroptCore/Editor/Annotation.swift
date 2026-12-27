import CoreGraphics
import Foundation

/// Tells one Annotation from another, also after it was changed.
public struct AnnotationID: Hashable, Sendable {
  private let value = UUID()

  /// Makes a new one, different from all others.
  public init() {}
}

/// An object placed over a Capture in the Editor.
///
/// Each kind is a `struct` in its own file. All positions are in pixels of the original image,
/// measured from its top left corner, so an Annotation stays in place when the crop changes.
public protocol Annotation: Equatable, Sendable {
  /// Stays the same when the user changes the Annotation.
  var id: AnnotationID { get }
  /// Contains everything `draw` draws. Outside it, `draw` may not even be called. A kind that
  /// changes the whole image, such as a Spotlight, gives `.infinite`.
  var bounds: CGRect { get }
  /// Whether a click at `point` hits it. `tolerance` is how far a click may miss, in pixels.
  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool
  /// Draws it. The Editor's window and the Export both use this, at any zoom.
  func draw(on canvas: AnnotationCanvas)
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
