import CoreGraphics

/// The proportions a crop keeps, as width to height.
public enum CropRatio: String, CaseIterable, Identifiable, Sendable {
  /// Any proportions.
  case free = "Free"
  /// Those of the whole image.
  case original = "Original"
  /// 1:1.
  case square = "1:1"
  /// 4:3.
  case standard = "4:3"
  /// 3:2.
  case photo = "3:2"
  /// 16:9.
  case wide = "16:9"
  /// 3:4.
  case standardUpright = "3:4"
  /// 2:3.
  case photoUpright = "2:3"
  /// 9:16.
  case tall = "9:16"

  /// Tells one ratio from another.
  public var id: Self { self }

  /// The name the user reads.
  public var title: String { rawValue }

  /// The same ratio turned on its side, or `nil` when there is none.
  public var swapped: Self? {
    switch self {
    case .free, .original, .square: nil
    case .standard: .standardUpright
    case .photo: .photoUpright
    case .wide: .tall
    case .standardUpright: .standard
    case .photoUpright: .photo
    case .tall: .wide
    }
  }

  /// Width divided by height, or `nil` when any proportions will do.
  func value(for image: CGSize) -> CGFloat? {
    switch self {
    case .free: nil
    case .original: image.width / image.height
    case .square: 1
    case .standard: 4 / 3
    case .photo: 3 / 2
    case .wide: 16 / 9
    case .standardUpright: 3 / 4
    case .photoUpright: 2 / 3
    case .tall: 9 / 16
    }
  }
}
