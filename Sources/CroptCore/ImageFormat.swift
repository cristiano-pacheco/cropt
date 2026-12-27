import UniformTypeIdentifiers

/// The kinds of file Cropt saves.
public enum ImageFormat: String, CaseIterable, Codable, Sendable {
  /// Keeps every pixel exact, and can be transparent.
  case png
  /// Smaller, with small changes to the pixels.
  case jpg

  /// The name the user reads.
  public var title: String {
    rawValue.uppercased()
  }

  var fileExtension: String { rawValue }

  var type: UTType {
    switch self {
    case .png: .png
    case .jpg: .jpeg
    }
  }
}
