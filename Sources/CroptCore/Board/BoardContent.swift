import CoreGraphics
import Foundation

/// One image on the Board. Its pixels never change, whatever the user does with it.
public struct BoardImage: Identifiable, Sendable {
  /// Tells one image on the Board from another.
  public struct ID: Hashable, Sendable {
    private let value = UUID()
  }

  /// Tells this image from the others.
  public let id = ID()
  /// The pixels, with the crop, the Annotations and the Redaction key that belong to them.
  let image: AnnotatedImage
  /// The same as plain pixels, for the window, which cannot draw `image` again for each frame. It
  /// was made away from the main thread. Whatever changes `image` has to replace both together.
  let flat: CGImage
  /// Where it is and how large, in points of the Board. The y grows downwards.
  var frame: CGRect

  /// An image at the size it had on screen, in no particular place.
  init(_ imported: ImportedImage) {
    image = AnnotatedImage(imported.levels, pixelsPerPoint: imported.pixelsPerPoint)
    // Without a crop and Annotations, both are the same.
    flat = imported.levels.full
    let size = imported.levels.size
    frame = CGRect(
      x: 0, y: 0, width: size.width / image.pixelsPerPoint,
      height: size.height / image.pixelsPerPoint)
  }
}

/// Everything the user can change on the Board.
///
/// It is a value, so an earlier copy can be kept. Copies share the pixels.
public struct BoardContent: Sendable {
  /// From bottom to top.
  public internal(set) var images: [BoardImage] = []

  /// What all images fill together. Empty when there is none.
  var bounds: CGRect { images.reduce(CGRect.null) { $0.union($1.frame) } }

  /// Puts new images on the Board, in their order. `BoardPlacement` decides where.
  mutating func add(_ new: [ImportedImage]) {
    images += BoardPlacement.place(new.map(BoardImage.init), after: images)
  }
}
