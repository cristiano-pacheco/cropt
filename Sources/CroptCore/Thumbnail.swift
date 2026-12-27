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
  public internal(set) var preview: CGImage
  /// How large the Capture was on screen, in points.
  public internal(set) var sizeOnScreen: CGSize
  /// The whole Capture. This is what leaves the app.
  var export: Export
  /// Whether the user has saved this Capture.
  var isSaved = false

  /// The largest preview, in pixels: sharp on a Retina display, which has 2 pixels per point, even
  /// when the user makes the Thumbnails larger later.
  static let previewLimit: CGSize = {
    let size = ThumbnailSize.large.points
    return CGSize(width: size.width * 2, height: size.height * 2)
  }()

  /// The buttons to show, in reading order.
  public var buttons: [ThumbnailButton] {
    [
      ThumbnailButton(title: "Copy", symbol: "doc.on.doc", action: .copy),
      isSaved
        ? ThumbnailButton(title: "Saved", symbol: "checkmark.circle.fill", action: .save)
        : ThumbnailButton(title: "Save", symbol: "square.and.arrow.down", action: .save),
      ThumbnailButton(title: "Edit", symbol: "pencil", action: .edit),
      ThumbnailButton(title: "Pin", symbol: "pin", action: .pin),
      ThumbnailButton(title: "Close", symbol: "xmark", action: .close),
    ]
  }
}

/// Something the user can do with a Thumbnail.
public enum ThumbnailAction: Equatable, Sendable {
  /// Put the whole image on the clipboard.
  case copy
  /// Write the whole image to a new file in the user's folder.
  case save
  /// Open the Capture in the Editor.
  case edit
  /// Keep the image floating above other windows. The Thumbnail stays, as after Copy and Save.
  case pin
  /// Take the Thumbnail off the screen and discard its Capture.
  case close
}

/// One button of a Thumbnail.
public struct ThumbnailButton: Equatable, Sendable {
  /// What the button does, in one word. The user reads it in the tooltip, and VoiceOver says it.
  public let title: String
  /// The name of the SF Symbol drawn on the button.
  public let symbol: String
  /// What happens when the user clicks the button.
  public let action: ThumbnailAction
}

/// What Cropt needs to show Quick Access, the stack of Thumbnails in a corner of the screen.
@MainActor
public protocol QuickAccessPresenting: AnyObject {
  /// Shows exactly these Thumbnails, oldest first, on `display`, where `layout` puts them. The ones
  /// that are no longer in the list disappear, and the others may have changed.
  func show(_ thumbnails: [Thumbnail], on display: Display, layout: QuickAccessLayout)
}
