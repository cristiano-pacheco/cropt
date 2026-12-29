import CroptCore
import Foundation

/// Stands in for the images on the user's disk and the panel that chooses some.
@MainActor
final class InMemoryImageFiles: ImageFileAccessing {
  /// What each file holds, by its name.
  var files: [String: Data] = [:]
  /// The names the user picks in the panel. Empty when the user cancels it.
  var choice: [String] = []

  func chooseImages() async -> [URL] {
    choice.map { URL(filePath: "/Users/me/Pictures").appending(component: $0) }
  }

  func read(_ file: URL) async throws -> Data {
    guard let data = files[file.lastPathComponent] else { throw CocoaError(.fileReadNoSuchFile) }
    return data
  }
}
