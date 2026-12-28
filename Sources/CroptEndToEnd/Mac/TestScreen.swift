import CoreGraphics
import CroptCore

/// A display that shows a picture in which every pixel is different, so a Capture that is one pixel
/// off is noticed.
@MainActor
final class TestScreen: ScreenCapturing {
  private(set) var picture: Picture
  let scale: CGFloat
  /// What Cropt sees when it asks for the windows on screen, from front to back.
  var windows: [ScreenWindow] = []
  let hasPermission = true
  /// What a Window Capture gives, when it is larger than any display.
  var windowPicture: Picture?
  /// Called when Cropt takes an image of the display.
  var willCapture: (() -> Void)?

  init(size: CGSize, scale: CGFloat) throws {
    self.scale = scale
    let picture = Picture.ofPlaces(
      width: Int(size.width * scale), height: Int(size.height * scale))
    guard let picture else { throw Failure("macOS cannot draw the picture of the screen") }
    self.picture = picture
  }

  /// Shows an app that looks like a real one instead.
  func show(_ example: ExampleScreen) throws {
    guard let picture = example.picture(scale: scale) else {
      throw Failure("macOS cannot draw the picture of the screen")
    }
    self.picture = picture
  }

  /// The part of the picture at `rect`, in points from the top left corner of the display.
  func picture(at rect: CGRect) -> Picture {
    picture.cropped(
      to: CGRect(
        x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale,
        height: rect.height * scale))
  }

  func openPermissionSettings() {}

  func image(of display: Display) async throws(ScreenCaptureError) -> CGImage {
    willCapture?()
    return try image(picture)
  }

  func imagesOfAllDisplays() async throws(ScreenCaptureError) -> [Display.ID: CGImage] {
    willCapture?()
    return [CGMainDisplayID(): try image(picture)]
  }

  func image(
    of window: ScreenWindow, includesShadow: Bool
  ) async throws(ScreenCaptureError) -> WindowImage {
    guard windows.contains(window) else { throw .windowGone }
    return WindowImage(
      image: try image(windowPicture ?? picture(at: window.frame)), pixelsPerPoint: scale)
  }

  /// One image: this display never changes.
  func frames(of area: AreaSelection) -> AsyncThrowingStream<CGImage, any Error> {
    AsyncThrowingStream { continuation in
      if let image = picture(at: area.rect).image { continuation.yield(image) }
    }
  }

  private func image(_ picture: Picture) throws(ScreenCaptureError) -> CGImage {
    guard let image = picture.image else { throw .failed }
    return image
  }
}
