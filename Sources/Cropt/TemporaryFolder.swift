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
    try Self.write(data, named: name, inNewFolderOf: folder)
  }

  func writeInBackground(_ data: Data, named name: String) async throws -> URL {
    try await Self.writeInBackground(data, named: name, inNewFolderOf: folder)
  }

  @concurrent
  private nonisolated static func writeInBackground(
    _ data: Data, named name: String, inNewFolderOf folder: URL
  ) async throws -> URL {
    try write(data, named: name, inNewFolderOf: folder)
  }

  private nonisolated static func write(
    _ data: Data, named name: String, inNewFolderOf folder: URL
  ) throws -> URL {
    // A random name that is never used twice, so no app ever finds another image in its place.
    let ownFolder = folder.appending(component: UUID().uuidString, directoryHint: .isDirectory)
    // Only this user may open the folders, even if the sandbox is ever turned off.
    try FileManager.default.createDirectory(
      at: ownFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let file = ownFolder.appending(component: name)
    do {
      try data.write(to: file, options: .withoutOverwriting)
    } catch {
      // Half an image is worse than none. When this fails too, `removeAll` tries again.
      try? FileManager.default.removeItem(at: ownFolder)
      throw error
    }
    return file
  }

  func contains(_ file: URL) -> Bool {
    fileManager.fileExists(atPath: file.path(percentEncoded: false))
  }

  func remove(_ file: URL) throws {
    let ownFolder = file.deletingLastPathComponent()
    guard ownFolder.deletingLastPathComponent().path == folder.path else {
      // Stops debug builds only: `write` puts every file in a folder of its own.
      assertionFailure("The file is not one of Cropt's temporary files")
      return
    }
    try removeIfPresent(ownFolder)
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
