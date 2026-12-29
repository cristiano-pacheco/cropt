import CoreGraphics

/// What the Board looks like: every place, size, corner and shadow.
///
/// The window shows it with layers, because drawing everything again for each frame is too slow, and
/// `BoardRenderer` draws the Export. Both take everything from here, so they match. Whatever is new
/// to see on the Board goes here first.
///
/// Two equal scenes give the same Export. Cropt compares them to know whether the user kept what is
/// on the Board, so nothing that only the window shows belongs here.
public struct BoardScene: Equatable, Sendable {
  /// One image as it lies on the page.
  public struct Picture: Identifiable, Equatable, Sendable {
    /// The image on the Board.
    public let id: BoardImage.ID
    /// What to draw in all of `frame`. The Annotations may reach beyond it.
    public let image: AnnotatedImage
    /// The same without Annotations as plain pixels, for a layer.
    public let flat: CGImage
    /// In points of the Board.
    public let frame: CGRect
    /// In points of the Board.
    public let cornerRadius: CGFloat
    /// The corners of the white sheet beneath, in points of the Board. They are a little rounder.
    /// With the same corners, a white line would shine through around them on a dark page.
    public var sheetRadius: CGFloat { cornerRadius * 1.15 }

    /// Where `area`, in pixels of the image, is on the Board.
    public func frame(of area: CGRect) -> CGRect {
      let crop = image.content.crop
      let scale = frame.width / crop.width
      return CGRect(
        x: frame.minX + (area.minX - crop.minX) * scale,
        y: frame.minY + (area.minY - crop.minY) * scale,
        width: area.width * scale, height: area.height * scale)
    }
  }

  /// The shadow under a picture, in points of the Board, with `y` downwards.
  public struct Shadow: Sendable {
    /// How far it lies below the picture.
    public let y: CGFloat
    /// The whole width of its soft edge.
    public let blur: CGFloat
    /// From 0 to 1. The colour is black.
    public let opacity: CGFloat
  }

  /// The space around everything, in points.
  static let margin: CGFloat = 48
  /// The corners of a picture. A small one gets less, or it would lose too much of its content.
  private static let cornerRadius: CGFloat = 10
  private static let mostOfSide: CGFloat = 1 / 8

  /// The shadow under every picture.
  public static let shadow = Shadow(y: 4, blur: 22, opacity: 0.2)
  /// Beneath the transparent parts of a picture, on every background, so that dark text in it stays
  /// legible.
  public static let paper = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

  /// All of the Export, in points of the Board. Empty when nothing is on it.
  public let page: CGRect
  /// What fills the page.
  public let background: BoardBackground
  /// From bottom to top.
  public let pictures: [Picture]
  /// The Annotations above all of them, from bottom to top.
  public let overlays: [Overlay]
  /// The same images in the order in which a person reads them.
  public let readingOrder: [BoardImage.ID]
  /// How many pixels the Export has for each point: those of the sharpest image.
  let pixelsPerPoint: CGFloat

  init(_ content: BoardContent) {
    let above = content.annotationsAbove
    // One numbering for the whole Board, whatever the Counters belong to.
    let counters = content.annotations.map(\.annotation).filter { $0 is CounterAnnotation }
    let numbers = Dictionary(
      zip(counters.map(\.id), 1...), uniquingKeysWith: { first, _ in first })
    overlays = content.annotations.filter { above.contains($0.annotation.id) }
      .map { Overlay(content: $0, number: numbers[$0.annotation.id]) }
    pictures = content.images.map { image in
      var annotated = image.image
      let own = content.annotations(of: image.id, without: above)
      annotated.content.annotations = own
      annotated.content.counterNumbers = numbers.filter { one in own.contains { $0.id == one.key } }
      let side = min(image.frame.width, image.frame.height)
      return Picture(
        id: image.id, image: annotated, flat: image.flat, frame: image.frame,
        cornerRadius: min(Self.cornerRadius, side * Self.mostOfSide))
    }
    background = content.background
    readingOrder = content.readingOrder
    page = Self.page(around: content.bounds)
    pixelsPerPoint = content.images.map(\.image.pixelsPerPoint).max() ?? 1
  }

  /// The page for images that fill `bounds`.
  static func page(around bounds: CGRect) -> CGRect {
    bounds.isEmpty ? .zero : bounds.insetBy(dx: -margin, dy: -margin)
  }
}
