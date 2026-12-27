import CoreGraphics

/// Why macOS did not give Cropt an image of the screen.
public enum ScreenCaptureError: Error {
  /// The user has not granted Screen Recording, or has taken it away.
  case permissionDenied
  /// Anything else, such as a display that was just unplugged.
  case failed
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
}
