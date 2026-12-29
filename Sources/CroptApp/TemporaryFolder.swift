import CroptCore
import Foundation

/// Keeps temporary files in one folder inside Cropt's own sandbox container.
@MainActor
final class TemporaryFolder: TemporaryFileStoring {
  private let folder: URL
  private let fileManager = FileManager.default
  /// When each file was written.
  private var dates: [URL: Date] = [:]

  /// Uses the sandbox's own temporary folder unless the caller gives another one.
  init(in parent: URL = FileManager.default.temporaryDirectory) {
    folder = parent.appending(component: "Thumbnails", directoryHint: .isDirectory)
  }

  func write(_ data: Data, named name: String) throws -> URL {
    remember(try Self.write(data, named: name, inNewFolderOf: folder))
  }

  func writeInBackground(_ data: Data, named name: String) async throws -> URL {
    remember(try await Self.writeInBackground(data, named: name, inNewFolderOf: folder))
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
    let ownFolder = try makeFolder(in: folder)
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

  func makeFolder() throws -> URL { try Self.makeFolder(in: folder) }

  private nonisolated static func makeFolder(in folder: URL) throws -> URL {
    // Only this user may open the folders, even if the sandbox is ever turned off.
    let onlyThisUser: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: onlyThisUser)
    excludeFromBackups(folder)
    // A random name that is never used twice, so no app ever finds another image in its place.
    let ownFolder = folder.appending(component: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: ownFolder, withIntermediateDirectories: true, attributes: onlyThisUser)
    return ownFolder
  }

  /// Keeps `folder`, with everything in it, out of Time Machine backups. An image that a drop or a
  /// crash leaves behind would otherwise live on in a backup after Cropt deletes it.
  ///
  /// `makeFolder` calls it every time, because `removeAll` deletes the folder and its mark with it.
  private nonisolated static func excludeFromBackups(_ folder: URL) {
    var folder = folder
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    // A drag or a copy matters more than the mark, so a failure does not stop it.
    try? folder.setResourceValues(values)
  }

  func isUnchanged(_ file: URL) -> Bool {
    guard let date = dates[file] else { return false }
    return modificationDate(of: file) == date
  }

  private func remember(_ file: URL) -> URL {
    // Without a date the file counts as changed, so it is only written again.
    dates[file] = modificationDate(of: file)
    return file
  }

  private func modificationDate(of file: URL) -> Date? {
    // Not `URL.resourceValues`, which can return an old value.
    let attributes = try? fileManager.attributesOfItem(atPath: file.path(percentEncoded: false))
    return attributes?[.modificationDate] as? Date
  }

  func remove(_ file: URL) throws {
    dates[file] = nil
    try removeFolder(file.deletingLastPathComponent())
  }

  func removeFolder(_ ownFolder: URL) throws {
    guard ownFolder.deletingLastPathComponent().path == folder.path else {
      // Stops debug builds only: `makeFolder` puts every folder there.
      assertionFailure("The file is not one of Cropt's temporary files")
      return
    }
    try removeIfPresent(ownFolder)
  }

  func removeAll() throws {
    dates = [:]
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
