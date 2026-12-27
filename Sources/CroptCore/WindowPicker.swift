import CoreGraphics

/// A display and where it is among the others.
public struct PlacedDisplay: Equatable, Sendable {
  /// The display.
  public let display: Display
  /// The top left corner of the display, in points from the top left corner of the main display.
  public let origin: CGPoint

  /// Describes where `display` is.
  public init(display: Display, origin: CGPoint) {
    self.display = display
    self.origin = origin
  }

  var frame: CGRect { CGRect(origin: origin, size: display.size) }
}

/// Finds the window under the pointer.
public struct WindowPicker: Sendable {
  private let windows: [ScreenWindow]
  private let displays: [PlacedDisplay]

  /// Ordinary windows are on layer 0 and floating ones a little higher. The Dock, on 20, covers its
  /// whole display, and the menu bar is above it. The wallpaper and its icons are below 0.
  private static let windowLayers = 0..<20

  /// `windows` are those on screen, from front to back.
  public init(windows: [ScreenWindow], displays: [PlacedDisplay]) {
    self.windows = windows.filter {
      !$0.isCropt && $0.opacity > 0 && Self.windowLayers.contains($0.layer)
    }
    self.displays = displays
  }

  /// The window the user sees at `point`, or `nil` where there is none to capture.
  ///
  /// `point` is in points from the top left corner of the main display.
  public func selection(at point: CGPoint) -> WindowSelection? {
    guard let window = windows.first(where: { $0.frame.contains(point) }) else { return nil }
    let display = displays.max { area(of: window, on: $0) < area(of: window, on: $1) }
    return display.map { WindowSelection(window: window, display: $0.display) }
  }

  /// How much of `window` is on `display`, in square points.
  private func area(of window: ScreenWindow, on display: PlacedDisplay) -> CGFloat {
    let part = window.frame.intersection(display.frame)
    return part.isNull ? 0 : part.width * part.height
  }
}
