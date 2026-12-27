import Foundation

/// What Cropt needs from the clipboard.
@MainActor
public protocol ClipboardWriting: AnyObject {
  /// Replaces what is on the clipboard with a PNG image. Returns whether it worked.
  func write(png: Data) -> Bool
}
