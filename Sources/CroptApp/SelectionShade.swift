import AppKit

/// Darkens a display around what the user selects.
///
/// Plain layers, and not a drawing: for a drawing as large as the display, macOS makes a picture of
/// 8 bytes for each pixel, and keeps it in the memory of Cropt long after the window is gone.
@MainActor
final class SelectionShade {
  /// The layer to put in a view whose y grows downwards.
  let root = CALayer()
  /// Above, below, left and right of the area.
  private let sides = (0..<4).map { _ in CALayer() }

  init() {
    for side in sides {
      side.backgroundColor = DesignColor.screenShade.nsColor.cgColor
      root.addSublayer(side)
    }
  }

  /// Darkens `room` except for `area`, or all of it without one.
  func show(around area: CGRect?, in room: CGRect) {
    let hole = area?.intersection(room) ?? .null
    let clear = hole.isEmpty ? CGRect(origin: room.origin, size: .zero) : hole
    let frames = [
      CGRect(x: room.minX, y: room.minY, width: room.width, height: clear.minY - room.minY),
      CGRect(x: room.minX, y: clear.maxY, width: room.width, height: room.maxY - clear.maxY),
      CGRect(
        x: room.minX, y: clear.minY, width: clear.minX - room.minX, height: clear.height),
      CGRect(x: clear.maxX, y: clear.minY, width: room.maxX - clear.maxX, height: clear.height),
    ]
    for (side, frame) in zip(sides, frames) { side.frame = frame }
  }
}

extension CATransaction {
  /// Makes changes of layers that show at once, without the usual fade.
  static func withoutAnimation(_ change: () -> Void) {
    begin()
    setDisableActions(true)
    change()
    commit()
  }
}
