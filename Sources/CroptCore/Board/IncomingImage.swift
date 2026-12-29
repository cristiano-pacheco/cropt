import Foundation

/// An image that the user drops or pastes on the Board, in the form that the other app offers.
public enum IncomingImage: Sendable {
  /// A file of the user. Cropt only reads it.
  case file(URL)
  /// A whole image file in memory, such as a PNG.
  case data(Data)
  /// A promised file, which the other app writes only when asked. The closure lets it write in the
  /// folder it gets, and returns the file. macOS wants the call before the drop is over.
  case promise(@MainActor (URL) async throws -> URL)
}

/// What Cropt needs from the clipboard to paste.
@MainActor
public protocol ClipboardReading: AnyObject {
  /// The images that the user copied, in their order. Call it only when the user pastes: what is on
  /// the clipboard at any other time is not Cropt's business.
  func readImages() -> [IncomingImage]
}
