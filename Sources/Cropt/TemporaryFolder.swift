import CroptCore
import Foundation

/// Keeps temporary files in one folder inside Cropt's own sandbox container.
@MainActor
final class TemporaryFolder: TemporaryFileStoring {
  private let folder: URL
  private let fileManager = FileManager.default

  /// Uses the sandbox's own temporary folder unless the caller gives another one.
  init(in parent: URL = FileManager.default.temporaryDirectory) {
    folder = parent.appending(component: "Thumbnails", directoryHint: .isDirectory)
  }

  func write(_ data: Data, named name: String) throws -> URL {
    // Only this user may open the folder, even if the sandbox is ever turned off.
    try fileManager.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let file = folder.appending(component: name)
    // Atomic, so an app that still reads the file of an earlier drag gets a whole image.
    try data.write(to: file, options: .atomic)
    return file
  }

  func remove(_ file: URL) throws {
    try removeIfPresent(file)
  }

  func removeAll() throws {
    try removeIfPresent(folder)
  }

  private func removeIfPresent(_ item: URL) throws {
    do {
      try fileManager.removeItem(at: item)
    } catch CocoaError.fileNoSuchFile {
      return  // Already gone, which is what the caller wants.
    }
  }
}
