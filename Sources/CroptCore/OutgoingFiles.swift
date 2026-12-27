import Foundation

/// The temporary files made for dragging and copying images into other apps.
///
/// Another app may read a file long after it got it. So a file never changes, and another version of
/// the image, perhaps without what the user had hidden, always gets a file of its own.
@MainActor
final class OutgoingFiles {
  /// Everything that decides what a file holds and what it is called.
  private struct Version: Hashable {
    let image: Export.ID
    let options: ExportOptions
    let name: String
  }

  private let temporaryFiles: any TemporaryFileStoring
  private let clipboard: any ClipboardWriting
  private let names: ExportNames
  private let settings: AppSettings
  private let messages: any MessagePresenting
  private var files: [ExportSource: [Version: URL]] = [:]

  init(
    _ temporaryFiles: any TemporaryFileStoring, clipboard: any ClipboardWriting,
    names: ExportNames, settings: AppSettings, messages: any MessagePresenting
  ) {
    self.temporaryFiles = temporaryFiles
    self.clipboard = clipboard
    self.names = names
    self.settings = settings
    self.messages = messages
  }

  // MARK: Writing

  /// Gives the file for a drag, here and now, because macOS wants it before the drag starts. With an
  /// Export that is already prepared, only the writing is left to do.
  ///
  /// `export` is `nil` when it could not be made. Returns `nil`, and tells the user, when there is no
  /// file.
  func fileForDragging(_ export: Export?, from source: ExportSource) -> URL? {
    do {
      guard let export else { throw CocoaError(.fileWriteUnknown) }
      let version = version(of: export)
      if let file = existingFile(version, from: source) { return file }
      guard let data = export.data(with: version.options) else {
        throw CocoaError(.fileWriteUnknown)
      }
      return remember(
        try temporaryFiles.write(data, named: version.name), as: version, from: source)
    } catch {
      // The drag cannot wait for the user to read a message.
      Task { _ = await messages.present(.dragFailed) }
      return nil
    }
  }

  /// Gives the file for a copy, made away from the main thread.
  func fileInBackground(with export: Export, from source: ExportSource) async throws -> URL {
    let version = version(of: export)
    if let file = existingFile(version, from: source) { return file }
    guard let data = await export.dataInBackground(with: version.options) else {
      throw CocoaError(.fileWriteUnknown)
    }
    return remember(
      try await temporaryFiles.writeInBackground(data, named: version.name), as: version,
      from: source)
  }

  private func version(of export: Export) -> Version {
    Version(
      image: export.id, options: settings.exportOptions,
      name: names.fileName(for: export.info).numbered(1))
  }

  private func existingFile(_ version: Version, from source: ExportSource) -> URL? {
    files[source]?[version].flatMap { temporaryFiles.contains($0) ? $0 : nil }
  }

  private func remember(_ file: URL, as version: Version, from source: ExportSource) -> URL {
    files[source, default: [:]][version] = file
    return file
  }

  // MARK: Deleting

  /// Deletes the files nobody needs: what they came from is not open any more, and they are not on
  /// the clipboard. When some cannot be deleted, deletes the others and tells the user.
  func deleteUnused(isOpen: (ExportSource) -> Bool) async {
    var hasFailed = false
    for (source, versions) in files where !isOpen(source) {
      let unused = versions.filter { !clipboard.offers($0.value) }
      // Forgotten even after a failure, so the user is told once. `deleteAll` tries again.
      let kept = versions.filter { unused[$0.key] == nil }
      files[source] = kept.isEmpty ? nil : kept
      for file in unused.values {
        do { try temporaryFiles.remove(file) } catch { hasFailed = true }
      }
    }
    if hasFailed { _ = await messages.present(.temporaryFileNotDeleted) }
  }

  /// Deletes every file, also those that a forced quit left behind, and tells the user when it
  /// cannot.
  func deleteAll() async {
    do { try temporaryFiles.removeAll() } catch {
      _ = await messages.present(.temporaryFileNotDeleted)
    }
  }

  /// Deletes every file when Cropt quits.
  func deleteAllAtQuit() {
    // There is no time left to tell the user about a failure. `deleteAll` tries again next time.
    try? temporaryFiles.removeAll()
  }
}
