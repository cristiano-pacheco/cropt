import Foundation

/// Puts Exports on the clipboard.
@MainActor
struct ExportCopier {
  private let clipboard: any ClipboardWriting
  private let files: OutgoingFiles
  private let settings: AppSettings
  private let messages: any MessagePresenting
  private let kept: KeptImages

  init(
    clipboard: any ClipboardWriting, files: OutgoingFiles, settings: AppSettings,
    messages: any MessagePresenting, kept: KeptImages
  ) {
    self.clipboard = clipboard
    self.files = files
    self.settings = settings
    self.messages = messages
    self.kept = kept
  }

  /// Copies `export`, which comes from `source`, and tells the user when it cannot or when there is
  /// nothing. Returns whether it worked.
  func copy(_ export: Export?, from source: ExportSource) async -> Bool {
    if let export, await write(export, from: source) { return true }
    _ = await messages.present(.copyFailed(source))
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
    var file: URL?
    if mode != .image {
      // Nothing waits after this. A file that is not on the clipboard yet would look unused.
      file = try? await files.fileInBackground(with: export, from: source)
      if file == nil { return false }
    }
    let content = ClipboardContent(
      png: png, file: file, isOfferedToOtherDevices: settings[.offersCopiesToOtherDevices])
    guard clipboard.write(content) else { return false }
    // The clipboard has the image itself then, and keeps it after Cropt quits.
    if png != nil { kept.insert(export.id) }
    return true
  }
}
