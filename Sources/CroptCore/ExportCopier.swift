import Foundation

/// Puts Exports on the clipboard.
@MainActor
struct ExportCopier {
  private let clipboard: any ClipboardWriting
  private let files: OutgoingFiles
  private let settings: AppSettings
  private let messages: any MessagePresenting

  init(
    clipboard: any ClipboardWriting, files: OutgoingFiles, settings: AppSettings,
    messages: any MessagePresenting
  ) {
    self.clipboard = clipboard
    self.files = files
    self.settings = settings
    self.messages = messages
  }

  /// Copies `export`, which comes from `source`, and tells the user when it cannot or when there is
  /// nothing. Returns whether it worked.
  func copy(_ export: Export?, from source: ExportSource) async -> Bool {
    if let export, await write(export, from: source) { return true }
    _ = await messages.present(.copyFailed)
    return false
  }

  private func write(_ export: Export, from source: ExportSource) async -> Bool {
    let mode = settings[.copyMode]
    var png: Data?
    if mode != .file {
      // Always a PNG: few apps take a JPG from the clipboard.
      png = await export.dataInBackground(with: settings.exportOptions(as: .png))
      if png == nil { return false }
    }
    guard mode != .image else { return clipboard.write(ClipboardContent(png: png, file: nil)) }

    // Nothing waits after this. A file that is not on the clipboard yet would look unused.
    guard let file = try? await files.fileInBackground(with: export, from: source) else {
      return false
    }
    return clipboard.write(ClipboardContent(png: png, file: file))
  }
}
