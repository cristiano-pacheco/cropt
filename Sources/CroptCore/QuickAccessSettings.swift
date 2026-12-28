import CoreGraphics

extension SettingKey where Value == ScreenCorner {
  /// The corner of the display where Quick Access starts.
  public static var quickAccessCorner: Self { Self("quickAccessCorner", default: .bottomLeft) }
}

extension SettingKey where Value == ThumbnailSize {
  /// How large every Thumbnail is.
  public static var thumbnailSize: Self { Self("thumbnailSize", default: .medium) }
}

extension SettingKey where Value == Bool {
  /// Whether the Thumbnail and the Editor close once the user copied, saved or dropped the image.
  public static var closesAfterExport: Self { Self("closesAfterExport", default: true) }
}

extension AppSettings {
  /// Where the user wants the Thumbnails.
  var quickAccessLayout: QuickAccessLayout {
    QuickAccessLayout(corner: self[.quickAccessCorner], size: self[.thumbnailSize])
  }
}

/// A corner of a display.
public enum ScreenCorner: String, CaseIterable, Codable, Sendable {
  /// The four corners, row by row.
  case topLeft, topRight, bottomLeft, bottomRight

  /// The name the user reads.
  public var title: String {
    switch self {
    case .topLeft: "Top left"
    case .topRight: "Top right"
    case .bottomLeft: "Bottom left"
    case .bottomRight: "Bottom right"
    }
  }

  var isLeft: Bool { self == .topLeft || self == .bottomLeft }
  var isTop: Bool { self == .topLeft || self == .topRight }
}

/// How large the Thumbnails are.
public enum ThumbnailSize: String, CaseIterable, Codable, Sendable {
  /// From the smallest to the largest.
  case small, medium, large

  /// The name the user reads.
  public var title: String { rawValue.capitalized }

  /// In points. Every size has room for the row of buttons.
  var points: CGSize {
    switch self {
    case .small: CGSize(width: 180, height: 144)
    case .medium: CGSize(width: 220, height: 172)
    case .large: CGSize(width: 300, height: 228)
    }
  }
}
