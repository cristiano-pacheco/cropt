import Foundation

/// The temporary files made for dragging images into other apps.
@MainActor
final class DraggedFiles {
  /// What the user dragged a file out of. The file exists until that closes.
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

  /// Deletes the files of `owner`.
  func remove(for owner: Owner) throws {
    for file in files.removeValue(forKey: owner) ?? [] { try temporaryFiles.remove(file) }
  }
}
