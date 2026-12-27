import Foundation

/// The temporary files made for dragging and copying images into other apps.
///
/// Another app may read a file long after it got it. So a file never changes, and another version of
/// the image, perhaps without what the user had hidden, always gets a file of its own.
@MainActor
final class OutgoingFiles {
  /// What the user dragged or copied a file out of.
  enum Owner: Hashable {
    case thumbnail(Thumbnail.ID)
    case editor(Editor.ID)
  }

  /// Everything that decides what a file holds and what it is called.
  private struct Version: Hashable {
    let image: Export.ID
    let options: ExportOptions
    let name: String

    init(of export: Export, options: ExportOptions, name: FileName) {
      image = export.id
      self.options = options
      self.name = name.numbered(1)
    }
  }

  private let temporaryFiles: any TemporaryFileStoring
  private var files: [Owner: [Version: URL]] = [:]

  init(_ temporaryFiles: any TemporaryFileStoring) {
    self.temporaryFiles = temporaryFiles
  }

  /// Gives a file with `export` for `owner`, here and now, because macOS wants the file before a drag
  /// starts. With an Export that is already prepared, only the writing is left to do.
  func file(
    with export: Export, options: ExportOptions, named name: FileName, for owner: Owner
  ) throws -> URL {
    let version = Version(of: export, options: options, name: name)
    if let file = existingFile(version, of: owner) { return file }
    guard let data = export.data(with: options) else { throw CocoaError(.fileWriteUnknown) }
    let file = try temporaryFiles.write(data, named: version.name)
    files[owner, default: [:]][version] = file
    return file
  }

  /// The same, away from the main thread.
  func fileInBackground(
    with export: Export, options: ExportOptions, named name: FileName, for owner: Owner
  ) async throws -> URL {
    let version = Version(of: export, options: options, name: name)
    if let file = existingFile(version, of: owner) { return file }
    guard let data = await export.dataInBackground(with: options) else {
      throw CocoaError(.fileWriteUnknown)
    }
    let file = try await temporaryFiles.writeInBackground(data, named: version.name)
    files[owner, default: [:]][version] = file
    return file
  }

  private func existingFile(_ version: Version, of owner: Owner) -> URL? {
    files[owner]?[version].flatMap { temporaryFiles.contains($0) ? $0 : nil }
  }

  /// Deletes every file that `isUnused`. When some cannot be deleted, deletes the others first and
  /// then throws.
  func remove(where isUnused: (Owner, URL) -> Bool) throws {
    var failure: (any Error)?
    for (owner, owned) in files {
      let unused = owned.filter { isUnused(owner, $0.value) }
      let kept = owned.filter { unused[$0.key] == nil }
      // Forgotten even after a failure, so the user is told once. `removeAll` tries again.
      files[owner] = kept.isEmpty ? nil : kept
      for file in unused.values {
        do { try temporaryFiles.remove(file) } catch { failure = error }
      }
    }
    if let failure { throw failure }
  }
}
