import Foundation

/// What Cropt needs from the disk for files that other apps read, such as dragged and copied ones.
///
/// Everything is kept in one folder that belongs to Cropt alone, so `removeAll` cannot touch the
/// user's files.
@MainActor
public protocol TemporaryFileStoring: AnyObject {
  /// Writes a file called `name`, replacing an earlier one, and returns where it is.
  func write(_ data: Data, named name: String) throws -> URL
  /// Deletes a file that `write` returned. Does nothing when the file is already gone.
  func remove(_ file: URL) throws
  /// Deletes every file, including those an earlier run of Cropt left behind.
  func removeAll() throws
}
