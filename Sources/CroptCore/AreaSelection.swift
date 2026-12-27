import CoreGraphics

/// The part of one display the user chose.
public struct AreaSelection: Equatable, Sendable {
  /// The display the area is on.
  public let display: Display
  /// The area in points, measured from the top left corner of the display.
  public let rect: CGRect

  /// Describes an area of `display`.
  public init(display: Display, rect: CGRect) {
    self.display = display
    self.rect = rect
  }

  /// The size of the image this area will give, in pixels, such as `640 × 480`.
  public var dimensions: String {
    let width = Int((rect.width * display.scale).rounded())
    let height = Int((rect.height * display.scale).rounded())
    return "\(width) × \(height)"
  }
}

/// Lets the user choose an area.
@MainActor
public protocol AreaSelecting: AnyObject {
  /// Shows `aids` and waits for the user to choose an area. Returns `nil` when the user cancels.
  ///
  /// The images in `aids` must be released before this returns.
  func selectArea(with aids: SelectionAids) async -> AreaSelection?
}
