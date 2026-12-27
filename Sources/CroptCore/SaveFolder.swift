import Foundation

/// A folder the user let Cropt save in.
public struct SaveFolder: Codable, Equatable, Sendable {
  /// Where the folder is, for showing to the user.
  public let path: String
  /// What macOS needs to let Cropt in again after a restart, even if the folder was moved.
  public let bookmark: Data

  /// Describes a folder the user chose.
  public init(path: String, bookmark: Data) {
    self.path = path
    self.bookmark = bookmark
  }

  /// The last part of the path.
  public var name: String {
    URL(filePath: path).lastPathComponent
  }
}

/// Why a file could not be saved.
public enum SaveFolderError: Error {
  /// The folder was deleted, or macOS no longer lets Cropt use it.
  case unavailable
  /// The folder already has something with that name.
  case nameTaken
  /// Anything else, such as a full disk.
  case failed
}

/// What Cropt needs from the disk to save where the user wants.
@MainActor
public protocol SaveFolderAccessing: AnyObject {
  /// Asks the user for a folder, starting at `current`, or at the Desktop when there is none.
  /// Returns `nil` when the user cancels.
  func chooseFolder(startingAt current: SaveFolder?) async throws(SaveFolderError) -> SaveFolder?
  /// Finds a folder again. The answer differs from `folder` when the user moved or renamed it.
  func refresh(_ folder: SaveFolder) throws(SaveFolderError) -> SaveFolder
  /// Writes a new file. Throws `nameTaken` instead of replacing what is there.
  func write(
    _ data: Data, named name: String, in folder: SaveFolder
  ) async throws(SaveFolderError)
}
