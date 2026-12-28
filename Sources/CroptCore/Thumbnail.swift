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
  /// A small copy of the Capture as edited so far, only for showing on screen. It is `nil` while
  /// Cropt still draws it. Show an empty card then, and never an earlier image, which may have what
  /// the user hides now.
  public internal(set) var preview: CGImage?
  /// How large the image is on screen without enlarging it, in points.
  public internal(set) var sizeOnScreen: CGSize
  /// The Capture before any edit. It never leaves Cropt once there are edits, because it may show
  /// what a Redaction hides.
  var original: Export
  /// What the user did in the Editor, or `nil` before the first time.
  var edits: EditedCapture?
  /// The flat image with the edits, or `nil` when the image is as it was captured.
  var edited: Export?
  /// The versions of the image that the user saved.
  var savedImages: Set<Export.ID> = []
  /// Whether the user has saved what the Thumbnail shows.
  var isSaved = false
  /// What the user just did with success, for a moment. Its button says so.
  public internal(set) var confirmed: ThumbnailAction?

  /// The whole image as edited so far. This is what leaves the app. While the Capture is in an
  /// Editor, `OpenEditors` has a newer one.
  var export: Export { edited ?? original }

  /// Keeps the file of a drag that was made ready, unless the image changed in the meantime.
  mutating func keep(_ ready: Export) {
    if edited?.id == ready.id { edited = ready }
    if original.id == ready.id { original = ready }
  }

  /// The largest preview, in pixels: sharp on a Retina display, which has 2 pixels per point, even
  /// when the user makes the Thumbnails larger later.
  static let previewLimit: CGSize = {
    let size = ThumbnailSize.large.points
    return CGSize(width: size.width * 2, height: size.height * 2)
  }()

  /// The buttons to show, in reading order.
  public var buttons: [ThumbnailButton] {
    [
      confirmed == .copy
        ? ThumbnailButton(title: "Copied", symbol: "checkmark.circle.fill", action: .copy)
        : ThumbnailButton(title: "Copy", symbol: "doc.on.doc", action: .copy),
      ThumbnailButton(title: "Edit", symbol: "pencil", action: .edit),
      isSaved
        ? ThumbnailButton(title: "Saved", symbol: "checkmark.circle.fill", action: .save)
        : ThumbnailButton(title: "Save", symbol: "square.and.arrow.down", action: .save),
      ThumbnailButton(title: "Pin", symbol: "pin", action: .pin),
      ThumbnailButton(title: "Close", symbol: "xmark", action: .close),
    ]
  }
}

/// Something the user can do with a Thumbnail.
public enum ThumbnailAction: Equatable, Sendable {
  /// Put the whole image on the clipboard. The Thumbnail then closes, unless the user chose
  /// otherwise in the settings. The same is true after saving.
  case copy
  /// Write the whole image to a new file in the user's folder.
  case save
  /// Open the Capture in the Editor.
  case edit
  /// Keep the image floating above other windows. The Thumbnail stays, as after Copy and Save.
  case pin
  /// Take the Thumbnail and its Editor off the screen. The Capture stays in Recently Closed.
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
  /// Shows exactly these, oldest first, on `display`, where `layout` puts them. The ones that are
  /// no longer in the list disappear, and the others may have changed. A Receipt takes the place of
  /// the Thumbnail with the same `id`.
  func show(_ items: [QuickAccessItem], on display: Display, layout: QuickAccessLayout)
}
