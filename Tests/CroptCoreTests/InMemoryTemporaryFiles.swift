import CroptCore
import Foundation

/// Stands in for Cropt's private folder on disk. It outlives one `InMemoryCropt`, as a disk does.
@MainActor
final class InMemoryTemporaryFiles: TemporaryFileStoring {
  /// What each file on the disk holds.
  private(set) var files: [URL: Data] = [:]
  /// The folders that are waiting for a file of another app.
  private(set) var folders: Set<URL> = []
  private var changedFiles: Set<URL> = []
  var refusesWrites = false
  var refusesRemovals = false
  /// Runs while a file for a copy is being written.
  var whileWriting: (() async -> Void)?

  func write(_ data: Data, named name: String) throws -> URL {
    if refusesWrites { throw CocoaError(.fileWriteOutOfSpace) }
    let url = URL(filePath: "/private-to-cropt").appending(components: UUID().uuidString, name)
    files[url] = data
    return url
  }

  func writeInBackground(_ data: Data, named name: String) async throws -> URL {
    await Task.yield()
    await whileWriting?()
    return try write(data, named: name)
  }

  func makeFolder() throws -> URL {
    if refusesWrites { throw CocoaError(.fileWriteOutOfSpace) }
    let folder = URL(filePath: "/private-to-cropt").appending(component: UUID().uuidString)
    folders.insert(folder)
    return folder
  }

  func removeFolder(_ folder: URL) throws {
    if refusesRemovals { throw CocoaError(.fileWriteNoPermission) }
    folders.remove(folder)
    files = files.filter { $0.key.deletingLastPathComponent().path != folder.path }
  }

  /// Another app writes a file that it promised.
  func anotherAppWrites(_ data: Data, named name: String, in folder: URL) -> URL {
    let file = folder.appending(component: name)
    files[file] = data
    return file
  }

  func isUnchanged(_ file: URL) -> Bool {
    files[file] != nil && !changedFiles.contains(file)
  }

  /// The user edits a file in the app it was dragged into.
  func changeInAnotherApp(_ file: URL) {
    files[file] = Data("changed".utf8)
    changedFiles.insert(file)
  }

  func remove(_ file: URL) throws {
    if refusesRemovals { throw CocoaError(.fileWriteNoPermission) }
    files[file] = nil
  }

  func removeAll() throws {
    if refusesRemovals { throw CocoaError(.fileWriteNoPermission) }
    files = [:]
    folders = []
  }
}
