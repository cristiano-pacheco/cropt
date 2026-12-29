import CroptCore
import Foundation

@testable import CroptApp

/// The images on the user's disk, and the panel that chooses some of them.
@MainActor
final class TestImageFiles: ImageFileAccessing {
  /// Where a scenario puts the images.
  let folder: URL
  /// The names the user picks in the panel, from the first to the last.
  var choice: [String] = []
  /// How long the disk takes to read a file, at least.
  var readingTime = Duration.zero

  init(_ folder: URL) throws {
    self.folder = folder
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }

  func chooseImages() async -> [URL] {
    choice.map { folder.appending(component: $0) }
  }

  func read(_ file: URL) async throws -> Data {
    if readingTime > .zero { try await Task.sleep(for: readingTime) }
    return try await ImageFiles.contents(of: file)
  }
}
