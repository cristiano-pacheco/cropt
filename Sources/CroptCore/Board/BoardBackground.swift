import CoreGraphics

/// What lies beneath the images on the Board. The list is short, so every choice looks good.
public enum BoardBackground: CaseIterable, Sendable {
  /// The first one, because it suits most documents.
  case white
  /// Sets white images apart from the page.
  case lightGrey
  /// For slides and pages that are dark.
  case dark
  /// Shows what is beneath the Export in another app. A JPG gets white instead.
  case transparent

  /// The colour of the page, or `nil` when there is none.
  public var color: CGColor? {
    switch self {
    case .white: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    case .lightGrey: CGColor(srgbRed: 0.914, green: 0.918, blue: 0.929, alpha: 1)
    case .dark: CGColor(srgbRed: 0.149, green: 0.153, blue: 0.169, alpha: 1)
    case .transparent: nil
    }
  }
}
