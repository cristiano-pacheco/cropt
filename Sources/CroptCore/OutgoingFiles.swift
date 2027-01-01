import Foundation

/// The temporary files made for dragging and copying images into other apps.
///
/// Another app may read a file long after it got it. So a file never changes, and another version
/// of the image, perhaps without what the user had hidden, always gets a file of its own.
@MainActor
final class OutgoingFiles {
  /// Everything that decides what a file holds and what it is called.
  private struct Version: Hashable {
    let image: Export.ID
    let options: ExportOptions
    let name: String
  }

  private struct File {
    let url: URL
    let source: ExportSource
    let version: Version
    let capture: CaptureInfo.ID
    /// When the app that took it in a drag has had enough time, or `nil` before that.
    var staysUntil: Date?

    /// Whether another app took it and may still read it at `time`.
    func isBeingRead(at time: Date) -> Bool {
      staysUntil.map { time < $0 } ?? false
    }
  }

  /// How long another app has to read a file that was dropped into it.
  private static let timeAfterDrop = Duration.seconds(600)

  private let temporaryFiles: any TemporaryFileStoring
  private let clipboard: any ClipboardWriting
  private let names: ExportNames
  private let settings: AppSettings
  private let messages: any MessagePresenting
  private let clock: any Timekeeping
  private let kept: KeptImages
  /// Oldest first.
  private var files: [File] = []
  /// The file that each Thumbnail or Editor, or the Board, gave to its last drag.
  private var dragged: [ExportSource: URL] = [:]

  init(
    _ temporaryFiles: any TemporaryFileStoring, clipboard: any ClipboardWriting,
    names: ExportNames, settings: AppSettings, messages: any MessagePresenting,
    clock: any Timekeeping, kept: KeptImages
  ) {
    self.temporaryFiles = temporaryFiles
    self.clipboard = clipboard
    self.names = names
    self.settings = settings
    self.messages = messages
    self.clock = clock
    self.kept = kept
  }

  // MARK: Writing

  /// Gives the file for a drag, here and now, because macOS wants it before the drag starts. With
  /// an Export that is already prepared, only the writing is left to do.
  ///
  /// `export` is `nil` when it could not be made. Returns `nil`, and tells the user, when there is
  /// no file.
  func fileForDragging(_ export: Export?, from source: ExportSource) -> URL? {
    do {
      guard let export else { throw CocoaError(.fileWriteUnknown) }
      let version = version(of: export)
      if let file = existingFile(version, from: source) {
        dragged[source] = file
        return file
      }
      guard let data = export.data(with: version.options) else {
        throw CocoaError(.fileWriteUnknown)
      }
      let file = try temporaryFiles.write(data, named: version.name)
      remember(file, as: version, of: export, from: source)
      dragged[source] = file
      return file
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
    let file = try await temporaryFiles.writeInBackground(data, named: version.name)
    remember(file, as: version, of: export, from: source)
    return file
  }

  private func version(of export: Export) -> Version {
    Version(
      image: export.id, options: settings.exportOptions,
      name: names.fileName(for: export.info).numbered(1))
  }

  /// The file to give out again, or `nil` to write another one. A dropped file is deleted soon, and
  /// one that another app changed is not the image any more.
  private func existingFile(_ version: Version, from source: ExportSource) -> URL? {
    files.first {
      $0.source == source && $0.version == version && $0.staysUntil == nil
        && temporaryFiles.isUnchanged($0.url)
    }?.url
  }

  private func remember(
    _ url: URL, as version: Version, of export: Export, from source: ExportSource
  ) {
    files.append(File(url: url, source: source, version: version, capture: export.info.id))
  }

  /// The Captures in a file on the clipboard that quitting would lose, because it deletes the file.
  /// The Board is no Capture, and `BoardSharing` knows whether it would be lost.
  var unkeptCaptures: Set<CaptureInfo.ID> {
    Set(
      files.filter {
        $0.source != .board && !kept.contains($0.version.image) && clipboard.offers($0.url)
      }
      .map(\.capture))
  }

  // MARK: Deleting

  /// Remembers that another app took the file of the last drag from `source`. Cropt cannot know when
  /// that app has read it, so the file stays for a while, whatever happens to `source`.
  func fileWasDropped(from source: ExportSource) {
    guard let url = dragged.removeValue(forKey: source),
      let index = files.firstIndex(where: { $0.url == url })
    else { return }
    kept.insert(files[index].version.image)
    files[index].staysUntil = clock.now + TimeInterval(Self.timeAfterDrop.components.seconds)
    Task {
      // While the user can still paste the file, it gets the same time again. Nothing cancels the
      // wait, so it never throws.
      repeat { try await clock.wait(for: Self.timeAfterDrop) } while clipboard.offers(url)
      await delete { $0.url == url }
    }
  }

  /// Remembers that the last drag from the Board ended and no app took the file.
  func boardDragWasCancelled() {
    dragged[.board] = nil
  }

  /// Whether the user is dragging the Board out, and the other app does not have the file yet.
  var isDraggingBoard: Bool { dragged[.board] != nil }

  /// Deletes the files nobody needs. A file on the clipboard stays. Any other one goes when what it
  /// came from is not open any more, or when its time after a drop is over. When some cannot be
  /// deleted, deletes the others and tells the user.
  func deleteUnused(isOpen: (ExportSource) -> Bool) async {
    await delete { file in
      !clipboard.offers(file.url)
        && (file.staysUntil == nil ? !isOpen(file.source) : !file.isBeingRead(at: clock.now))
    }
  }

  private func delete(where isUnused: (File) -> Bool) async {
    let unused = files.filter(isUnused).map(\.url)
    // Forgotten even after a failure, so the user is told once. `deleteAll` tries again.
    files.removeAll { unused.contains($0.url) }
    var hasFailed = false
    for file in unused {
      do { try temporaryFiles.remove(file) } catch { hasFailed = true }
    }
    if hasFailed { _ = await messages.present(.temporaryFileNotDeleted) }
  }

  /// Whether no other app may still read a file.
  var isEmpty: Bool { files.isEmpty }

  /// Deletes every file, also those that the last quit left behind, and tells the user when it
  /// cannot.
  func deleteAll() async {
    do { try temporaryFiles.removeAll() } catch {
      _ = await messages.present(.temporaryFileNotDeleted)
    }
  }

  /// Deletes the files when Cropt quits, except those just dropped into an app that may still read
  /// them. The next start deletes these.
  func deleteAtQuit() {
    let staying = files.filter { $0.isBeingRead(at: clock.now) }
    // There is no time left to tell the user about a failure. `deleteAll` tries again next time.
    guard !staying.isEmpty else {
      try? temporaryFiles.removeAll()
      return
    }
    for file in files where !staying.contains(where: { $0.url == file.url }) {
      try? temporaryFiles.remove(file.url)
    }
  }
}
