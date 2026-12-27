import CroptCore
import Foundation

/// The folder where the user saves.
@MainActor
final class TestSaveFolder: SaveFolderAccessing {
  private let url: URL
  /// How many times Cropt asked for a folder.
  private(set) var timesAsked = 0
  /// Whether the user closes that question without an answer.
  var isCancelled = false
  /// What the disk says to the next writes, or `nil` when they work.
  var failure: SaveFolderError?
  /// The files that `newestFile` gave already.
  private var known: Set<URL> = []

  init(_ url: URL) throws {
    self.url = url
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  /// The saved files, by name.
  var files: [URL] {
    let files = try? FileManager.default.contentsOfDirectory(
      at: url, includingPropertiesForKeys: nil)
    return (files ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  /// The file saved last. The scenario has to know that there is one.
  var newestFile: URL {
    get throws {
      let new = files.filter { !known.contains($0) }
      guard let file = new.first, new.count == 1 else {
        throw Failure("there are \(new.count) new files")
      }
      known.insert(file)
      return file
    }
  }

  func chooseFolder(startingAt current: SaveFolder?) async throws(SaveFolderError) -> SaveFolder? {
    timesAsked += 1
    return isCancelled ? nil : SaveFolder(path: url.path(percentEncoded: false), bookmark: Data())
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
