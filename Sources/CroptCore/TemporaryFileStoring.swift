import Foundation

/// What Cropt needs from the disk for files that other apps read, such as dragged and copied ones,
/// and for those that other apps write for Cropt.
///
/// Everything is kept in one folder that belongs to Cropt alone, so `removeAll` cannot touch the
/// user's files.
@MainActor
public protocol TemporaryFileStoring: AnyObject {
  /// Writes a file called `name` in a new folder of its own, and returns where it is. An earlier
  /// file stays as it was, because another app may still read it.
  func write(_ data: Data, named name: String) throws -> URL
  /// The same as `write`, away from the main thread.
  func writeInBackground(_ data: Data, named name: String) async throws -> URL
  /// Whether a file that `write` returned is still there, as it was written. macOS may clear
  /// temporary files by itself, and the user may edit one in another app.
  func isUnchanged(_ file: URL) -> Bool
  /// Deletes a file that `write` returned. Does nothing when the file is already gone.
  func remove(_ file: URL) throws
  /// Makes a new folder in which another app writes a file for Cropt.
  func makeFolder() throws -> URL
  /// Deletes a folder that `makeFolder` returned, with everything in it.
  func removeFolder(_ folder: URL) throws
  /// Deletes every file, including those an earlier run of Cropt left behind.
  func removeAll() throws
}
