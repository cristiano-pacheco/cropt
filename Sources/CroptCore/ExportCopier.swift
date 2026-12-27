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
  /// `whenCopied` runs before `finish` returns. Copies one after another, so the clipboard ends
  /// with what the user copied last.
  func copy(
    from owner: OutgoingFiles.Owner, whenCopied: @escaping @MainActor () -> Void = {},
    _ makeExport: @escaping @MainActor () async -> Export?
  ) async -> Bool {
    let earlier = last
    let copy = Task {
      _ = await earlier?.value
      let isCopied = await write(makeExport(), from: owner)
      if isCopied { whenCopied() }
      return isCopied
    }
    last = copy
    if await copy.value { return true }
    _ = await messages.present(.copyFailed)
    return false
  }

  /// Waits for the copies that have started. The user is told about those that fail.
  func finish() async {
    _ = await last?.value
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

    let file = try? await files.fileInBackground(
      with: export, options: settings.exportOptions, named: names.fileName(for: export.info),
      for: owner)
    // Nothing waits from here on. A file that is not on the clipboard yet would look unused.
    guard let file else { return false }
    return clipboard.write(ClipboardContent(png: png, file: file))
  }
}
