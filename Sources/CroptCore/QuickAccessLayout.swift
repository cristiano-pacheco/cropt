import CoreGraphics

/// Decides where each Thumbnail goes: from the bottom right corner upwards, then in new columns to
/// the left.
public struct QuickAccessLayout: Equatable, Sendable {
  /// The size of every Thumbnail, in points.
  public let thumbnailSize = CGSize(width: 220, height: 172)
  /// The space between the Thumbnails and the edges of the area.
  private let margin: CGFloat = 16
  /// The space between two Thumbnails.
  private let gap: CGFloat = 12

  /// Describes the standard layout.
  public init() {}

  /// Where to put `count` Thumbnails, oldest first, inside `area`.
  ///
  /// Both use macOS screen coordinates, in points measured from the bottom left. When the whole area
  /// is full, new Thumbnails start again at the corner, on top of the oldest ones.
  public func frames(count: Int, in area: CGRect) -> [CGRect] {
    let step = CGSize(width: thumbnailSize.width + gap, height: thumbnailSize.height + gap)
    let rows = max(1, Int((area.height - 2 * margin + gap) / step.height))
    let columns = max(1, Int((area.width - 2 * margin + gap) / step.width))
    return (0..<count).map { index in
      let place = index % (rows * columns)
      let origin = CGPoint(
        x: area.maxX - margin - thumbnailSize.width - CGFloat(place / rows) * step.width,
        y: area.minY + margin + CGFloat(place % rows) * step.height)
      return CGRect(origin: origin, size: thumbnailSize)
    }
  }
}
