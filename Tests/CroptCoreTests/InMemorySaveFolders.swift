import CroptCore
import Foundation

/// Stands in for the user's folders and the panel that chooses one. It outlives one
/// `InMemoryCropt`, as a disk does.
@MainActor
final class InMemorySaveFolders: SaveFolderAccessing {
  /// The path the user picks in the panel, or `nil` when the user cancels it.
  var choice: String? = "/Users/me/Desktop"
  /// What each file holds, by its full path.
  var files: [String: Data] = [:]
  /// Folders that were deleted or that macOS no longer lets Cropt use.
  var unavailable: Set<String> = []
  /// Where the user moved a folder. Its old bookmark still finds it, as on macOS.
  var moved: [String: String] = [:]
  var isFull = false
  /// Runs while a file is being written, as on a slow disk.
  var whileWriting: (() async -> Void)?
  private(set) var timesAskedToChoose = 0

  func chooseFolder(startingAt current: SaveFolder?) async throws(SaveFolderError) -> SaveFolder? {
    timesAskedToChoose += 1
    return choice.map { SaveFolder(path: $0, bookmark: Data($0.utf8)) }
  }

  func refresh(_ folder: SaveFolder) throws(SaveFolderError) -> SaveFolder {
    guard let original = String(data: folder.bookmark, encoding: .utf8) else { throw .unavailable }
    let path = moved[original] ?? original
    guard !unavailable.contains(path) else { throw .unavailable }
    return SaveFolder(path: path, bookmark: Data(path.utf8))
  }

  func write(
    _ data: Data, named name: String, in folder: SaveFolder
  ) async throws(SaveFolderError) {
    await whileWriting?()
    guard !unavailable.contains(folder.path) else { throw .unavailable }
    guard !isFull else { throw .failed }
    let path = folder.path + "/" + name
    // Most Macs treat `A.png` and `a.png` as the same file.
    guard !files.keys.contains(where: { $0.lowercased() == path.lowercased() }) else {
      throw .nameTaken
    }
    files[path] = data
  }
}
