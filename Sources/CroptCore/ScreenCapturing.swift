import CoreGraphics

/// Why macOS did not give Cropt an image of the screen.
public enum ScreenCaptureError: Error {
  /// The user has not granted Screen Recording, or has taken it away.
  case permissionDenied
  /// The chosen window is no longer on screen: it was closed, hidden or minimised.
  case windowGone
  /// Anything else, such as a display that was just unplugged.
  case failed
}

/// An image of one window.
public struct WindowImage: Sendable {
  let image: CGImage
  let pixelsPerPoint: CGFloat

  /// `pixelsPerPoint` is the scale of the image itself. The window may have moved to another
  /// display since the user chose it.
  public init(image: CGImage, pixelsPerPoint: CGFloat) {
    self.image = image
    self.pixelsPerPoint = pixelsPerPoint
  }
}

/// What Cropt needs from the screen.
@MainActor
public protocol ScreenCapturing: AnyObject {
  /// Whether macOS says Cropt may record the screen.
  ///
  /// macOS can answer with an old value, so `image(of:)` can still throw `permissionDenied`.
  var hasPermission: Bool { get }

  /// Opens the place in System Settings where the user grants the permission.
  func openPermissionSettings()

  /// Takes an image of the whole display at full resolution, without Cropt's own windows.
  func image(of display: Display) async throws(ScreenCaptureError) -> CGImage

  /// Takes an image like `image(of:)` of every display, all as close to the same moment as macOS
  /// allows. It throws when any display fails, so there is never only a part of the displays.
  func imagesOfAllDisplays() async throws(ScreenCaptureError) -> [Display.ID: CGImage]

  /// Takes an image of one window at full resolution, without what is in front of it or behind it.
  ///
  /// What the window does not cover is transparent. That can include empty margins of any size,
  /// which CroptCore cuts off. Throws `windowGone` when the window is no longer on screen.
  func image(
    of window: ScreenWindow, includesShadow: Bool
  ) async throws(ScreenCaptureError) -> WindowImage

  /// Gives an image of `area` at full resolution, without Cropt's own windows, now and each time
  /// what it shows changes.
  ///
  /// It never waits for a slow reader: the newest image replaces one that nobody took yet. It goes
  /// on until the reader stops, or throws a `ScreenCaptureError`.
  func frames(of area: AreaSelection) -> AsyncThrowingStream<CGImage, any Error>
}
