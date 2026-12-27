import CoreGraphics
import CroptCore

/// Stands in for the real displays: each display shows a known image.
@MainActor
final class InMemoryScreen: ScreenCapturing {
  var hasPermission = true
  /// Makes the next captures fail, as when macOS refuses them.
  var failure: ScreenCaptureError?
  private(set) var isPermissionSettingsOpen = false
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
}
