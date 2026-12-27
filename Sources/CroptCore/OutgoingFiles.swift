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
  /// An owner has several when the user changed how files are named between two drags.
  private var files: [Owner: Set<URL>] = [:]

  init(_ temporaryFiles: any TemporaryFileStoring) {
    self.temporaryFiles = temporaryFiles
  }

  /// Writes a file for `owner`, with a number in its name when another owner has that name.
  func write(_ data: Data, named fileName: FileName, for owner: Owner) throws -> URL {
    let others = files.filter { $0.key != owner }.values.joined()
    // Most Macs treat `A.png` and `a.png` as the same file.
    let taken = Set(others.map { $0.lastPathComponent.lowercased() })
    var number = 1
    while taken.contains(fileName.numbered(number).lowercased()) { number += 1 }
    let file = try temporaryFiles.write(data, named: fileName.numbered(number))
    files[owner, default: []].insert(file)
    return file
  }

  /// Deletes every file that `isUnused`. When some cannot be deleted, deletes the others first and
  /// then throws.
  func remove(where isUnused: (Owner, URL) -> Bool) throws {
    var failure: (any Error)?
    for (owner, owned) in files {
      let unused = owned.filter { isUnused(owner, $0) }
      let kept = owned.subtracting(unused)
      // Forgotten even after a failure, so the user is told once. `removeAll` tries again.
      files[owner] = kept.isEmpty ? nil : kept
      for file in unused {
        do { try temporaryFiles.remove(file) } catch { failure = error }
      }
    }
    if let failure { throw failure }
  }
}
