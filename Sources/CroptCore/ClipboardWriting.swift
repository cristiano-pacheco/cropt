import Foundation

/// What Cropt puts on the clipboard: one image, in one or two forms. The app that pastes takes the
/// form it prefers.
public struct ClipboardContent: Equatable, Sendable {
  /// The image itself.
  public let png: Data?
  /// A file with the image.
  public let file: URL?
  /// Whether macOS may offer it to the user's other Apple devices.
  public let isOfferedToOtherDevices: Bool
}

/// What Cropt needs from the clipboard.
@MainActor
public protocol ClipboardWriting: AnyObject {
  /// Replaces what is on the clipboard with `content`. Returns whether it worked.
  func write(_ content: ClipboardContent) -> Bool
  /// Whether the user can still paste `file`: Cropt wrote it, and nothing was copied since.
  func offers(_ file: URL) -> Bool
}

/// What copying puts on the clipboard.
public enum CopyMode: String, CaseIterable, Codable, Sendable {
  /// The image, for apps that show it where the user pastes.
  case image
  /// A file with the image, for apps that take files, such as Finder.
  case file
  /// Both, and the app that pastes chooses.
  case imageAndFile

  /// The name the user reads.
  public var title: String {
    switch self {
    case .image: "Image"
    case .file: "File"
    case .imageAndFile: "Image and file"
    }
  }
}

extension SettingKey where Value == CopyMode {
  /// What copying puts on the clipboard.
  public static var copyMode: Self { Self("copyMode", default: .image) }
}

extension SettingKey where Value == Bool {
  /// Whether macOS may offer copied images to the user's other Apple devices.
  public static var offersCopiesToOtherDevices: Self {
    Self("offersCopiesToOtherDevices", default: false)
  }
}
