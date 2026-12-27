import CryptoKit
import Foundation

/// The temporary files made for dragging and copying images into other apps.
@MainActor
final class OutgoingFiles {
  /// What the user dragged or copied a file out of.
  enum Owner: Hashable {
    case thumbnail(Thumbnail.ID)
    case editor(Editor.ID)
  }

  private let temporaryFiles: any TemporaryFileStoring
  /// The files of each owner, and what identifies their content. An owner has several when their
  /// name or content changed in between.
  private var files: [Owner: [URL: SHA256.Digest]] = [:]

  init(_ temporaryFiles: any TemporaryFileStoring) {
    self.temporaryFiles = temporaryFiles
  }

  /// Writes a file for `owner`, with a number in its name when another owner has that name.
  ///
  /// It replaces an earlier file of the same owner, but never changes one that `isInUse`: the user
  /// may have hidden something in that version.
  func write(
    _ data: Data, named fileName: FileName, for owner: Owner,
    keeping isInUse: (URL) -> Bool = { _ in false }
  ) throws -> URL {
    let content = SHA256.hash(data: data)
    let others = files.filter { $0.key != owner }.values.flatMap(\.keys)
    let changed = files[owner, default: [:]].filter { isInUse($0.key) && $0.value != content }.keys
    // Most Macs treat `A.png` and `a.png` as the same file.
    let taken = Set((others + changed).map { $0.lastPathComponent.lowercased() })
    var number = 1
    while taken.contains(fileName.numbered(number).lowercased()) { number += 1 }
    let file = try temporaryFiles.write(data, named: fileName.numbered(number))
    files[owner, default: [:]][file] = content
    return file
  }

  /// Deletes every file that `isUnused`. When some cannot be deleted, deletes the others first and
  /// then throws.
  func remove(where isUnused: (Owner, URL) -> Bool) throws {
    var failure: (any Error)?
    for (owner, owned) in files {
      let unused = owned.keys.filter { isUnused(owner, $0) }
      let kept = owned.filter { !unused.contains($0.key) }
      // Forgotten even after a failure, so the user is told once. `removeAll` tries again.
      files[owner] = kept.isEmpty ? nil : kept
      for file in unused {
        do { try temporaryFiles.remove(file) } catch { failure = error }
      }
    }
    if let failure { throw failure }
  }
}
