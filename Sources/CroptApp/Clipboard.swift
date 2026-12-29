import AppKit
import CroptCore

/// Writes to the real macOS clipboard, and reads it when the user pastes.
@MainActor
final class Clipboard: ClipboardWriting, ClipboardReading {
  private let pasteboard: NSPasteboard
  /// The file Cropt wrote last, and the number macOS gave the clipboard then. macOS changes the
  /// number whenever an app copies something.
  private var written: (file: URL, changeCount: Int)?

  init(_ pasteboard: NSPasteboard) {
    self.pasteboard = pasteboard
  }

  func write(_ content: ClipboardContent) -> Bool {
    // Empties the clipboard too. macOS keeps the option until something else is copied.
    pasteboard.prepareForNewContents(with: content.isOfferedToOtherDevices ? [] : .currentHostOnly)
    written = nil
    // Written as a URL object, so macOS also lets sandboxed apps read the file they paste.
    if let file = content.file, !pasteboard.writeObjects([file as NSURL]) { return false }
    if let png = content.png {
      // Part of the same item: two items would paste the image twice.
      pasteboard.addTypes([.png], owner: nil)
      guard pasteboard.setData(png, forType: .png) else {
        // Half of it would offer a file that Cropt is about to delete.
        pasteboard.clearContents()
        return false
      }
    }
    written = content.file.map { ($0, pasteboard.changeCount) }
    return true
  }

  func readImages() -> [IncomingImage] { pasteboard.incomingImages() }

  func offers(_ file: URL) -> Bool {
    // Compares numbers instead of reading the clipboard, which macOS would tell the user about.
    written?.file == file && written?.changeCount == pasteboard.changeCount
  }
}
