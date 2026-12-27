import AppKit
import CroptCore

/// Writes to the real macOS clipboard.
@MainActor
final class Clipboard: ClipboardWriting {
  private let pasteboard: NSPasteboard

  init(_ pasteboard: NSPasteboard) {
    self.pasteboard = pasteboard
  }

  func write(png: Data) -> Bool {
    pasteboard.clearContents()
    return pasteboard.setData(png, forType: .png)
  }
}
