import CroptCore
import Foundation

/// Stands in for Cropt's private folder on disk. It outlives one `InMemoryCropt`, as a disk does.
@MainActor
final class InMemoryTemporaryFiles: TemporaryFileStoring {
  /// What each file on the disk holds.
  private(set) var files: [URL: Data] = [:]
  var refusesWrites = false
  var refusesRemovals = false

  func write(_ data: Data, named name: String) throws -> URL {
    if refusesWrites { throw CocoaError(.fileWriteOutOfSpace) }
    let url = URL(filePath: "/private-to-cropt").appending(components: UUID().uuidString, name)
    files[url] = data
    return url
  }

  func writeInBackground(_ data: Data, named name: String) async throws -> URL {
    await Task.yield()
    return try write(data, named: name)
  }

  func contains(_ file: URL) -> Bool {
    files[file] != nil
  }

  func remove(_ file: URL) throws {
    if refusesRemovals { throw CocoaError(.fileWriteNoPermission) }
    files[file] = nil
  }

  func removeAll() throws {
    if refusesRemovals { throw CocoaError(.fileWriteNoPermission) }
    files = [:]
  }
}
