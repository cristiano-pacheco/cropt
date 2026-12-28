import CroptCore
import Foundation

/// The folder where the user saves.
@MainActor
final class TestSaveFolder: SaveFolderAccessing {
  private let url: URL
  /// How many times Cropt asked for a folder.
  private(set) var timesAsked = 0
  /// What the disk says to the next writes, or `nil` when they work.
  var failure: SaveFolderError?
  /// The files that `takeNewFile` gave already.
  private var known: Set<URL> = []

  init(_ url: URL) throws {
    self.url = url
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  /// The saved files, by name.
  var files: [URL] {
    get throws {
      try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
  }

  /// The one file that was saved since the last call.
  func takeNewFile() throws -> URL {
    let new = try files.filter { !known.contains($0) }
    guard let file = new.first, new.count == 1 else {
      throw Failure("there are \(new.count) new files")
    }
    known.insert(file)
    return file
  }

  func chooseFolder(startingAt current: SaveFolder?) async throws(SaveFolderError) -> SaveFolder? {
    timesAsked += 1
    return SaveFolder(path: url.path(percentEncoded: false), bookmark: Data())
  }

  func refresh(_ folder: SaveFolder) throws(SaveFolderError) -> SaveFolder {
    if let failure { throw failure }
    return folder
  }

  func write(
    _ data: Data, named name: String, in folder: SaveFolder
  ) async throws(SaveFolderError) {
    if let failure { throw failure }
    do {
      // The name shows up only when the whole file is there, so no scenario reads half of it.
      let part = url.deletingLastPathComponent().appending(component: UUID().uuidString)
      try data.write(to: part)
      try FileManager.default.moveItem(at: part, to: url.appending(component: name))
    } catch CocoaError.fileWriteFileExists {
      throw .nameTaken
    } catch {
      throw .failed
    }
  }
}
