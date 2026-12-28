import CroptCore
import Darwin
import Foundation
import System

/// A file that Cropt has just created and is about to fill.
///
/// Someone else may be able to write in the same folder. Everything goes through the descriptor
/// that created the file, because the name may lead to another file a moment later.
struct NewFile: ~Copyable {
  private let path: FilePath
  private let descriptor: FileDescriptor
  private let identity: Identity?

  /// Creates an empty file, only if nothing has that name, not even a link.
  init(at file: URL) throws(SaveFolderError) {
    path = FilePath(file.path(percentEncoded: false))
    do {
      descriptor = try FileDescriptor.open(
        path, .writeOnly, options: [.create, .exclusiveCreate, .noFollow, .closeOnExec],
        permissions: Self.permissions)
    } catch {
      throw Self.reason(for: error)
    }
    identity = Identity(of: descriptor)
  }

  /// Writes all of `data` and closes the file. When it cannot, it removes the file again.
  consuming func write(_ data: Data) throws(SaveFolderError) {
    do {
      // Goes on after a partial or an interrupted write.
      try descriptor.writeAll(data)
    } catch {
      discard()
      throw .failed
    }
    do {
      // A network folder may report a failed write only here. `FileHandle.close` hides it.
      try descriptor.close()
    } catch {
      // The descriptor is gone even after a failed close, so its number is not used again.
      removeFromFolder()
      throw .failed
    }
  }

  /// Gives up on a file that is still open. Half an image is worse than none.
  consuming func discard() {
    // Empties this file wherever it is now, in case it can no longer be found by name.
    _ = ftruncate(descriptor.rawValue, 0)
    try? descriptor.close()
    removeFromFolder()
  }

  /// Removes the file if its name still leads to it.
  ///
  /// macOS can only remove by name, so someone could still swap the file after the check. `unlink`
  /// then removes one name from this folder. It never follows a link or empties a folder.
  private borrowing func removeFromFolder() {
    guard let identity, identity == Identity(at: path) else { return }
    _ = unsafe path.withPlatformString { unsafe unlink($0) }
  }

  /// Everyone may read and only the user may write, as with other files on a Mac. The folder
  /// decides who gets that far, and people share captures through shared folders.
  private static let permissions: FilePermissions = [.ownerReadWrite, .groupRead, .otherRead]

  private static func reason(for error: any Error) -> SaveFolderError {
    switch error {
    case Errno.fileExists:
      .nameTaken
    // Another folder helps with these, so Cropt asks for one.
    case Errno.noSuchFileOrDirectory, Errno.notDirectory, Errno.permissionDenied,
      Errno.notPermitted, Errno.readOnlyFileSystem:
      .unavailable
    default:
      .failed
    }
  }
}

/// What tells one file from every other, whatever its name is.
private struct Identity: Equatable {
  private let volume: dev_t
  private let number: ino_t

  init?(of descriptor: FileDescriptor) {
    var status = stat()
    guard unsafe fstat(descriptor.rawValue, &status) == 0 else { return nil }
    self.init(status)
  }

  /// Looks at a link itself, not at what it leads to.
  init?(at path: FilePath) {
    var status = stat()
    guard unsafe path.withPlatformString({ unsafe lstat($0, &status) }) == 0 else { return nil }
    self.init(status)
  }

  private init(_ status: stat) {
    volume = status.st_dev
    number = status.st_ino
  }
}
