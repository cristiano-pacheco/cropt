import CoreGraphics

/// An image kept floating above other windows.
///
/// A Pin has its own copy of the image as it was when it was pinned, only in memory. Later edits do
/// not change it, and copying and saving give exactly what it shows. The user can close the
/// Thumbnail it came from.
public struct Pin: Identifiable, Sendable {
  /// Tells one Pin from another while Cropt runs.
  public struct ID: Hashable, Sendable {
    let number: Int
  }

  /// Tells this Pin from the others.
  public let id: ID
  /// The Capture it is from.
  let thumbnail: Thumbnail.ID
  /// The image it shows, for copying and saving.
  let export: Export
  /// The whole image, with all its pixels.
  public let image: CGImage
  /// How large the image was on screen, in points.
  public let sizeOnScreen: CGSize
  /// Where the Pin first appears. The user can move it to another display.
  public let display: Display
  /// How much of what is behind the Pin shows through.
  public internal(set) var opacity = PinOpacity.full
  /// What the user just did with success, for a moment.
  public internal(set) var confirmed: PinAction?

  /// The menu above the opacity.
  public static let menu: [PinAction] = [.copy, .save, .edit]
  /// The menu below the opacity.
  public static let closingMenu: [PinAction] = [.close, .closeAll]
}

/// How solid a Pin is. Even the lowest one is easy to find on the screen.
public enum PinOpacity: Int, CaseIterable, Sendable {
  /// Nothing shows through.
  case full = 100
  /// Hides most of what is behind it.
  case high = 80
  /// Lets the user read what is behind it.
  case low = 60
  /// Mostly see-through.
  case lowest = 40

  /// The text the user reads.
  public var title: String { "\(rawValue)%" }
  /// The same as a part of 1, as macOS wants it.
  public var fraction: Double { Double(rawValue) / 100 }
}

/// Something the user can do with a Pin, besides moving and resizing its window.
public enum PinAction: Equatable, Sendable {
  /// Put the image on the clipboard. The Pin stays, as after saving.
  case copy
  /// Write the image to a new file in the user's folder.
  case save
  /// Open the Capture in its Editor. The Pin stays as it is.
  case edit
  /// Make the Pin more or less solid.
  case setOpacity(PinOpacity)
  /// Take the Pin off the screen. When the Capture is nowhere else, it goes to Recently Closed.
  case close
  /// Take every Pin off the screen.
  case closeAll

  /// The name in the menu, which the user reads.
  public var title: String {
    switch self {
    case .copy: "Copy"
    case .save: "Save"
    case .edit: "Edit"
    case .setOpacity(let opacity): opacity.title
    case .close: "Close Pin"
    case .closeAll: "Close All Pins"
    }
  }
}

/// What Cropt needs to show Pins.
@MainActor
public protocol PinPresenting: AnyObject {
  /// Shows exactly these Pins, oldest first. The ones that are no longer in the list disappear, and
  /// the others may have changed.
  func show(_ pins: [Pin])
}
