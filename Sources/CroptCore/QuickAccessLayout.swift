import CoreGraphics

/// Decides where each Thumbnail goes: from a corner of the display up or down, then in new columns
/// towards the other side.
public struct QuickAccessLayout: Equatable, Sendable {
  private let corner: ScreenCorner
  /// The size of every Thumbnail, in points.
  private let thumbnailSize: CGSize
  /// The space between the Thumbnails and the edges of the area.
  private let margin: CGFloat = 16
  /// The space between two Thumbnails.
  private let gap: CGFloat = 12

  /// Describes a stack that starts in `corner`.
  public init(corner: ScreenCorner = .bottomLeft, size: ThumbnailSize = .medium) {
    self.corner = corner
    thumbnailSize = size.points
  }

  /// The height of a Receipt, in points.
  public static let receiptHeight: CGFloat = 44

  /// Where a Receipt goes in the `place` of its Thumbnail: at the edge nearest the corner.
  public func receiptFrame(in place: CGRect) -> CGRect {
    CGRect(
      x: place.minX, y: corner.isTop ? place.maxY - Self.receiptHeight : place.minY,
      width: place.width, height: Self.receiptHeight)
  }

  /// Where to put `count` Thumbnails, oldest first, inside `area`.
  ///
  /// Both use macOS screen coordinates, in points measured from the bottom left. When the whole
  /// area is full, new Thumbnails start again at the corner, on top of the oldest ones.
  public func frames(count: Int, in area: CGRect) -> [CGRect] {
    let step = CGSize(width: thumbnailSize.width + gap, height: thumbnailSize.height + gap)
    let rows = max(1, Int((area.height - 2 * margin + gap) / step.height))
    let columns = max(1, Int((area.width - 2 * margin + gap) / step.width))
    return (0..<count).map { index in
      let place = index % (rows * columns)
      // How far the Thumbnail is from the edges that meet in the corner.
      let fromSide = margin + CGFloat(place / rows) * step.width
      let fromEnd = margin + CGFloat(place % rows) * step.height
      let origin = CGPoint(
        x: corner.isLeft
          ? area.minX + fromSide : area.maxX - fromSide - thumbnailSize.width,
        y: corner.isTop
          ? area.maxY - fromEnd - thumbnailSize.height : area.minY + fromEnd)
      return CGRect(origin: origin, size: thumbnailSize)
    }
  }
}
