import CroptCore
import Foundation

/// Stands in for the macOS clipboard.
@MainActor
final class InMemoryClipboard: ClipboardWriting {
  private(set) var png: Data?
  private(set) var file: URL?
  private(set) var isOfferedToOtherDevices = false
  var refusesWrites = false
  /// Runs when Cropt writes, just before the content changes.
  var whileWriting: (() -> Void)?

  init(png: Data? = nil) {
    self.png = png
  }

  func write(_ content: ClipboardContent) -> Bool {
    whileWriting?()
    guard !refusesWrites else { return false }
    png = content.png
    file = content.file
    isOfferedToOtherDevices = content.isOfferedToOtherDevices
    return true
  }

  func offers(_ file: URL) -> Bool {
    self.file == file
  }

  /// The user copies something in another app.
  func replaceFromAnotherApp() {
    png = nil
    file = nil
  }
}
