import CoreGraphics
import Observation

/// The crop of one image on the Board, from choosing the crop tool until the user applies or cancels
/// it. It is the crop of the Editor: points are in pixels of the original image.
///
/// The Board stays as it is meanwhile, and takes the new crop over at the end, as one step to undo.
@MainActor
@Observable
public final class BoardCrop: ImageEditing {
  /// The image that the user crops.
  public let imageID: BoardImage.ID
  /// Where all of the image lies on the Board while the user crops. What the crop keeps lies where
  /// it did before.
  public let frame: CGRect
  @ObservationIgnored private weak var board: Board?
  @ObservationIgnored private let before: EditorContent

  init(_ image: BoardImage, in content: BoardContent, board: Board, settings: AppSettings) {
    imageID = image.id
    frame = image.frame(of: image.image.renderer.imageBounds)
    self.board = board
    var annotated = image.image
    annotated.content.annotations = content.allAnnotations(of: image.id)
    annotated.content.counterNumbers = content.counterNumbers
    before = annotated.content
    super.init(annotated, settings: settings, startingWith: .select)
    choose(.crop)
  }

  /// Whether applying it now would change the Board.
  var changesImage: Bool { !content.looksSame(as: before) }

  /// From the pixels of the image to the Board.
  public var toBoard: CGAffineTransform {
    let scale = frame.width / renderer.imageBounds.width
    return CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: frame.minX, ty: frame.minY)
  }

  override public func applyCrop() {
    guard isCropping else { return }
    super.applyCrop()
    board?.cropEnded(self)
  }

  override public func cancelCrop() {
    guard isCropping else { return }
    super.cancelCrop()
    board?.cropEnded(self)
  }
}

extension BoardPlacement {
  /// Keeps only `crop` of the image `id`, in pixels of its original. What stays is seen where it was
  /// and as large as it was. Then a tidy layout lines the images up again.
  static func crop(
    _ id: BoardImage.ID, to crop: CGRect, ratio: CropRatio, in content: inout BoardContent
  ) {
    guard let index = content.images.firstIndex(where: { $0.id == id }) else { return }
    let old = content.images[index].image.content.crop
    guard content.images[index].crop(to: crop, ratio: ratio) else { return }
    content.annotationsFollowCrop(of: id, from: old, to: crop)
    layOut(&content)
  }
}
