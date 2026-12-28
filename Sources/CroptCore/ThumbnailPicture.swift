import CoreGraphics

/// Which part of an image a Thumbnail shows, and where on its card.
///
/// An image fills the card when little is cut away. Of a much taller one the top shows, and of a
/// much wider one the left, because reading starts there. Nothing is ever enlarged.
struct ThumbnailPicture {
  /// How much may be cut away without telling the user.
  private static let largestCut = 0.35

  /// The part to draw, from 0 to 1 of the width and the height, from the top left corner.
  let part: CGRect
  /// How large that part is on screen without enlarging it, in points.
  let size: CGSize
  /// Whether so much is missing that the user has to know.
  let isMostlyCut: Bool

  /// Describes the picture of an image that is `imageSize` points large on screen. It is the same
  /// for every size of the Thumbnails, because they all have about the same shape.
  init(of imageSize: CGSize) {
    let card = ThumbnailSize.large.points
    let scale = min(1, max(card.width / imageSize.width, card.height / imageSize.height))
    let shown = CGSize(
      width: min(1, card.width / scale / imageSize.width),
      height: min(1, card.height / scale / imageSize.height))
    isMostlyCut = 1 - shown.width * shown.height > Self.largestCut
    let origin =
      isMostlyCut ? .zero : CGPoint(x: (1 - shown.width) / 2, y: (1 - shown.height) / 2)
    part = CGRect(origin: origin, size: shown)
    size = CGSize(width: imageSize.width * shown.width, height: imageSize.height * shown.height)
  }

  /// Where the part goes on a card, in points from its top left corner. It can reach over the edge.
  func frame(on card: CGSize) -> CGRect {
    let scale = min(1, max(card.width / size.width, card.height / size.height))
    let drawn = CGSize(width: size.width * scale, height: size.height * scale)
    func start(_ length: CGFloat, on cardLength: CGFloat) -> CGFloat {
      if isMostlyCut, length > cardLength { return 0 }
      // On whole points, so an image that keeps its size stays sharp.
      return ((cardLength - length) / 2).rounded()
    }
    return CGRect(
      origin: CGPoint(
        x: start(drawn.width, on: card.width), y: start(drawn.height, on: card.height)),
      size: drawn)
  }

  /// The pixels of the part in an image, or in a part of one, that covers `area`.
  func pixels(in area: CGRect) -> CGRect {
    CGRect(
      x: area.minX + part.minX * area.width, y: area.minY + part.minY * area.height,
      width: part.width * area.width, height: part.height * area.height
    ).integral.intersection(area)
  }
}
