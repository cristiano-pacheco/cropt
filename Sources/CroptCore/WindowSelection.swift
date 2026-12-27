import CoreGraphics

/// A window of any app, on screen now.
///
/// It leaves out the window's title on purpose: titles are private, and what Cropt does not know
/// cannot end up in a log, a file name or an image.
public struct ScreenWindow: Equatable, Identifiable, Sendable {
  /// The number macOS gives the window.
  public let id: UInt32
  /// Where the window is, in points, without its shadow. The origin is the top left corner of the
  /// main display.
  public let frame: CGRect
  /// How high macOS keeps the window: 0 for ordinary windows, more for those that stay in front.
  public let layer: Int
  /// From 0, invisible, to 1.
  public let opacity: Double
  /// Whether the window is Cropt's own.
  public let isCropt: Bool

  /// Describes a window.
  public init(id: UInt32, frame: CGRect, layer: Int, opacity: Double, isCropt: Bool) {
    self.id = id
    self.frame = frame
    self.layer = layer
    self.opacity = opacity
    self.isCropt = isCropt
  }
}

/// The window the user chose.
public struct WindowSelection: Equatable, Sendable {
  /// The chosen window.
  public let window: ScreenWindow
  /// The display that shows most of the window.
  public let display: Display

  /// Describes a chosen window.
  public init(window: ScreenWindow, display: Display) {
    self.window = window
    self.display = display
  }
}

/// Lets the user choose a window.
@MainActor
public protocol WindowSelecting: AnyObject {
  /// Waits for the user to choose a window. Returns `nil` when the user cancels.
  ///
  /// It only chooses. By the time Cropt captures the window, it can be closed.
  func selectWindow() async -> WindowSelection?
}
