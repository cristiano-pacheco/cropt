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
  private let images: [Display.ID: CGImage]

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

  func frames(of area: AreaSelection) -> AsyncThrowingStream<CGImage, any Error> {
    AsyncThrowingStream { continuation in
      for image in scrolling { continuation.yield(image) }
      // Without a failure the stream stays open, as the real one does while nothing moves.
      if let scrollingFailure { continuation.finish(throwing: scrollingFailure) }
    }
  }
}
