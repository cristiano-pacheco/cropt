import CroptCore
import Foundation

/// Stands in for the macOS clipboard.
@MainActor
final class InMemoryClipboard: ClipboardWriting {
  private(set) var png: Data?
  var refusesWrites = false

  init(png: Data? = nil) {
    self.png = png
  }

  func write(png: Data) -> Bool {
    guard !refusesWrites else { return false }
    self.png = png
    return true
  }
}
