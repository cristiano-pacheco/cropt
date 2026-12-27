import CoreGraphics
import CroptCore

/// Stands in for the real displays: each display shows a known image.
@MainActor
final class InMemoryScreen: ScreenCapturing {
  var hasPermission = true
  /// Makes the next captures fail, as when macOS refuses them.
  var failure: ScreenCaptureError?
  private(set) var isPermissionSettingsOpen = false
  /// What the selected area shows, one image after another, while the user scrolls.
  var scrolling: [CGImage] = []
  /// Ends the scrolling with an error after the last image, as when a display is unplugged.
  var scrollingFailure: ScreenCaptureError?
  /// What each display shows now.
  var images: [Display.ID: CGImage]
  /// What each open window looks like.
  var windows: [ScreenWindow.ID: InMemoryWindow] = [:]

  init(images: [Display.ID: CGImage] = [:]) {
    self.images = images
  }

  func openPermissionSettings() {
    isPermissionSettingsOpen = true
  }

  func image(of display: Display) async throws(ScreenCaptureError) -> CGImage {
    if let failure { throw failure }
    guard let image = images[display.id] else { throw .failed }
    return image
  }

  func imagesOfAllDisplays() async throws(ScreenCaptureError) -> [Display.ID: CGImage] {
    if let failure { throw failure }
    return images
  }

  func image(
    of window: ScreenWindow, includesShadow: Bool
  ) async throws(ScreenCaptureError) -> WindowImage {
    if let failure { throw failure }
    guard let window = windows[window.id] else { throw .windowGone }
    return WindowImage(
      image: includesShadow ? window.withShadow : window.withoutShadow,
      pixelsPerPoint: window.pixelsPerPoint)
  }

  func frames(of area: AreaSelection) -> AsyncThrowingStream<CGImage, any Error> {
    AsyncThrowingStream { continuation in
      // Without a script, the area shows its part of the display and nothing moves.
      let still = images[area.display.id]?.cropping(
        to: area.rect.applying(
          CGAffineTransform(scaleX: area.display.scale, y: area.display.scale)))
      for image in scrolling.isEmpty ? [still].compactMap(\.self) : scrolling {
        continuation.yield(image)
      }
      // Without a failure the stream stays open, as the real one does while nothing moves.
      if let scrollingFailure { continuation.finish(throwing: scrollingFailure) }
    }
  }
}

/// Stands in for a window: macOS draws it with or without its shadow.
struct InMemoryWindow {
  let withShadow: CGImage
  let withoutShadow: CGImage
  /// The scale of the display the window is on now.
  var pixelsPerPoint: CGFloat = 1
}
