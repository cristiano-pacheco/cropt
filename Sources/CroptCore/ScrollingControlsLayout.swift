import CoreGraphics

/// Decides where the preview and the buttons of a Scrolling Capture go.
public struct ScrollingControlsLayout: Equatable, Sendable {
  /// The space for the preview inside the panel, in points.
  public let previewSize = CGSize(width: 216, height: 276)
  /// The size of the panel, in points.
  private let panelSize = CGSize(width: 240, height: 420)
  /// The space between the panel and the area, and between the panel and the screen edges.
  private let gap: CGFloat = 12

  /// Describes the standard layout.
  public init() {}

  /// Where to put the panel for a captured `area`, inside the `visible` part of its display.
  ///
  /// All of them use macOS screen coordinates, in points measured from the bottom left. The panel
  /// goes beside the area. When there is no room, it covers the right side of the area.
  public func panelFrame(beside area: CGRect, in visible: CGRect) -> CGRect {
    let left = area.minX - gap - panelSize.width
    let right = area.maxX + gap
    let x: CGFloat
    if right + panelSize.width <= visible.maxX {
      x = right
    } else if left >= visible.minX {
      x = left
    } else {
      x = visible.maxX - gap - panelSize.width
    }
    // Level with the top of the area, but always completely visible.
    let y = min(
      max(area.maxY - panelSize.height, visible.minY + gap), visible.maxY - gap - panelSize.height)
    return CGRect(origin: CGPoint(x: x, y: y), size: panelSize)
  }
}
