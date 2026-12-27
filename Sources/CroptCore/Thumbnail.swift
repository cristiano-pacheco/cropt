import CoreGraphics
import Foundation

/// The small floating preview of one Capture in Quick Access.
public struct Thumbnail: Identifiable, Sendable {
  /// Tells one Thumbnail from another while Cropt runs.
  public struct ID: Hashable, Sendable {
    let number: Int
  }

  /// Tells this Thumbnail from the others.
  public let id: ID
  /// A small copy of the Capture, only for showing on screen.
  public let preview: CGImage
  /// How large the Capture was on screen, in points.
  public let sizeOnScreen: CGSize
  /// The whole Capture at full resolution. This is what leaves the app.
  let png: Data
}

/// Something the user can do with a Thumbnail.
public enum ThumbnailAction: Equatable, Sendable {
  /// Put the whole image on the clipboard.
  case copy
  /// Take the Thumbnail off the screen and discard its Capture.
  case close
}

/// One button of a Thumbnail.
public struct ThumbnailButton: Equatable, Sendable {
  /// The text the user reads.
  public let title: String
  /// What happens when the user clicks the button.
  public let action: ThumbnailAction
}

/// What Cropt needs to show Quick Access, the stack of Thumbnails in a corner of the screen.
@MainActor
public protocol QuickAccessPresenting: AnyObject {
  /// Shows exactly these Thumbnails, oldest first, on `display`. The ones that are no longer in the
  /// list disappear.
  func show(_ thumbnails: [Thumbnail], on display: Display)
}
