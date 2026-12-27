/// Puts Exports on the clipboard.
@MainActor
struct ExportCopier {
  let clipboard: any ClipboardWriting
  let messages: any MessagePresenting

  /// Copies `export`, and tells the user when it cannot or when there is none. Returns whether it
  /// worked.
  func copy(_ export: Export?) async -> Bool {
    guard let png = await export?.dataInBackground(as: .png), clipboard.write(png: png) else {
      _ = await messages.present(.copyFailed)
      return false
    }
    return true
  }
}
