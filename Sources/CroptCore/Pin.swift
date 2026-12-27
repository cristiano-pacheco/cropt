import CoreGraphics

/// An image kept floating above other windows.
///
/// A Pin has its own copy of the image, only in memory. It does not need the Thumbnail it came
/// from, and nothing done to it changes the Capture.
public struct Pin: Identifiable, Sendable {
  /// Tells one Pin from another while Cropt runs.
  public struct ID: Hashable, Sendable {
    let number: Int
  }

  /// Tells this Pin from the others.
  public let id: ID
  /// The image it shows and the Capture that image is from.
  let source: (image: Export.ID, capture: CaptureInfo.ID)
  /// The whole image, with all its pixels.
  public let image: CGImage
  /// How large the image was on screen, in points.
  public let sizeOnScreen: CGSize
  /// Where the Pin first appears. The user can move it to another display.
  public let display: Display
  /// How much of what is behind the Pin shows through.
  public internal(set) var opacity = PinOpacity.full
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
  /// Make the Pin more or less solid.
  case setOpacity(PinOpacity)
  /// Take the Pin off the screen and free its image.
  case close
}

/// What Cropt needs to show Pins.
@MainActor
public protocol PinPresenting: AnyObject {
  /// Shows exactly these Pins, oldest first. The ones that are no longer in the list disappear, and
  /// the others may have changed.
  func show(_ pins: [Pin])
}
