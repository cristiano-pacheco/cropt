import Foundation

/// Puts Exports on the clipboard.
@MainActor
final class ExportCopier {
  private let clipboard: any ClipboardWriting
  private let files: OutgoingFiles
  private let names: ExportNames
  private let settings: AppSettings
  private let messages: any MessagePresenting
  /// The copy that started last.
  private var last: Task<Bool, Never>?

  init(
    clipboard: any ClipboardWriting, files: OutgoingFiles, names: ExportNames,
    settings: AppSettings, messages: any MessagePresenting
  ) {
    self.clipboard = clipboard
    self.files = files
    self.names = names
    self.settings = settings
    self.messages = messages
  }

  /// Copies what `makeExport` gives, which comes from `owner`, and tells the user when it cannot or
  /// when there is nothing. Returns whether it worked.
  ///
  /// Copies one after another, so the clipboard ends with what the user copied last.
  func copy(
    from owner: OutgoingFiles.Owner, _ makeExport: @escaping @MainActor () async -> Export?
  ) async -> Bool {
    let earlier = last
    let copy = Task {
      _ = await earlier?.value
      return await write(makeExport(), from: owner)
    }
    last = copy
    if await copy.value { return true }
    _ = await messages.present(.copyFailed)
    return false
  }

  private func write(_ export: Export?, from owner: OutgoingFiles.Owner) async -> Bool {
    guard let export else { return false }
    let mode = settings[.copyMode]
    var png: Data?
    if mode != .file {
      // Always a PNG: few apps take a JPG from the clipboard.
      png = await export.dataInBackground(with: settings.exportOptions(as: .png))
      if png == nil { return false }
    }
    guard mode != .image else { return clipboard.write(ClipboardContent(png: png, file: nil)) }

    let options = settings.exportOptions
    let name = names.fileName(for: export.info)
    guard let data = await export.dataInBackground(with: options) else { return false }
    // Nothing waits from here on. A file that is not on the clipboard yet would look unused.
    guard let file = try? files.write(data, named: name, for: owner) else { return false }
    return clipboard.write(ClipboardContent(png: png, file: file))
  }
}
