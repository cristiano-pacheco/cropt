import CoreGraphics
import Foundation

/// One image on the Board. Its pixels never change, whatever the user does with it.
public struct BoardImage: Identifiable, Sendable {
  /// Tells one image on the Board from another.
  public struct ID: Hashable, Sendable {
    private let value = UUID()
  }

  /// Tells this image from the others.
  public private(set) var id = ID()
  /// The pixels, with the crop and the Redaction key that belong to them. The Annotations are in
  /// `BoardContent.annotations`, and `BoardScene` adds them.
  private(set) var image: AnnotatedImage
  /// What the crop keeps, as plain pixels, for the window, which cannot draw `image` again for each frame. It
  /// was made away from the main thread. Whatever changes `image` has to replace both together.
  private(set) var flat: CGImage
  /// Where it is and how large, in points of the Board. The y grows downwards. Only
  /// `BoardPlacement` changes it.
  var frame: CGRect
  /// Whether the user chose this size, so a tidy layout leaves it.
  var isSized = false

  /// How large it was on screen, in points. A layout may show it smaller.
  var naturalSize: CGSize {
    let crop = image.content.crop.size
    return CGSize(
      width: crop.width / image.pixelsPerPoint, height: crop.height / image.pixelsPerPoint)
  }

  /// An image at the size it had on screen, in no particular place.
  init(_ imported: ImportedImage) {
    image = AnnotatedImage(imported.levels, pixelsPerPoint: imported.pixelsPerPoint)
    // Without a crop and Annotations, both are the same.
    flat = imported.levels.full
    frame = .zero
    frame.size = naturalSize
  }

  /// Where `area`, in pixels of the original image, lies on the Board.
  func frame(of area: CGRect) -> CGRect {
    Self.frame(of: area, whenSeeing: image.content.crop, at: frame)
  }

  /// Where the whole original image would lie, with what the crop took away.
  var wholeFrame: CGRect { frame(of: image.renderer.imageBounds) }

  /// The same for any image, of which `crop` is seen at `frame`.
  static func frame(of area: CGRect, whenSeeing crop: CGRect, at frame: CGRect) -> CGRect {
    let scale = frame.width / crop.width
    return CGRect(
      x: frame.minX + (area.minX - crop.minX) * scale,
      y: frame.minY + (area.minY - crop.minY) * scale,
      width: area.width * scale, height: area.height * scale)
  }

  /// Keeps only `crop`, in whole pixels of the original image. What is left stays where it was.
  /// Returns `false`, and changes nothing, when there are no such pixels.
  mutating func crop(to crop: CGRect, ratio: CropRatio) -> Bool {
    // It shares the pixels with the original, so nothing is copied here.
    guard let flat = image.renderer.levels.full.cropping(to: crop) else { return false }
    frame = frame(of: crop)
    self.flat = flat
    image.content.crop = crop
    image.content.cropRatio = ratio
    return true
  }

  /// The same image once more. It keeps the Redaction key: the same pixels hidden with another key
  /// would tell more about what is beneath.
  func copy() -> Self {
    var copy = self
    copy.id = ID()
    return copy
  }
}

/// Everything the user can change on the Board.
///
/// It is a value, so an earlier copy can be kept. Copies share the pixels.
public struct BoardContent: Sendable {
  /// From bottom to top.
  public internal(set) var images: [BoardImage] = []
  /// From bottom to top, whatever they belong to. The images themselves have none.
  var annotations: [BoardAnnotation] = []
  /// What the user chose last.
  public internal(set) var layout = BoardLayout.grid
  /// The last tidy layout, in which new images also arrive while the user places them freely.
  var tidyLayout = BoardLayout.grid
  /// What lies beneath the images.
  var background = BoardBackground.white
  /// Where each image is while the layout is tidy. Free does not use it.
  var rows: BoardRows = []

  /// What all images fill together. Null when there is none.
  var imageBounds: CGRect { images.reduce(CGRect.null) { $0.union($1.frame) } }
  /// The same with the Annotations, which can reach beyond their image.
  var bounds: CGRect { imageBounds.union(annotationBounds) }

  /// The order in which a person reads the images, whatever covers what.
  var readingOrder: [BoardImage.ID] {
    (layout.isTidy ? rows : BoardPlacement.readingRows(of: images)).flatMap { $0 }
  }

  /// The topmost image at `point`, in points of the Board.
  func image(at point: CGPoint) -> BoardImage? { images.last { $0.frame.contains(point) } }

  /// Whether nothing was changed between the two.
  func isSame(as other: BoardContent) -> Bool {
    layout == other.layout && tidyLayout == other.tidyLayout
      && background == other.background && rows == other.rows
      && annotations.elementsEqual(other.annotations, by: { $0.isSame(as: $1) })
      && images.elementsEqual(other.images) {
        $0.id == $1.id && $0.frame == $1.frame && $0.image.content == $1.image.content
      }
  }
}
