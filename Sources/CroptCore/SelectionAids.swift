import CoreGraphics

/// What helps the user during one selection. It holds images of the screen, so let go of it when
/// the selection ends.
@MainActor
public struct SelectionAids {
  /// Whether two lines across the display follow the pointer.
  public let showsCrosshair: Bool
  /// Whether a `Magnifier` follows the pointer.
  public let showsMagnifier: Bool
  /// How to select, for a user who has not done it often, or `nil`.
  public let hint: String?

  /// What each display showed when the selection started, or `nil` without Frozen Screen.
  private let frozenImages: [Display.ID: CGImage]?
  private let screen: any ScreenCapturing

  init(
    settings: AppSettings, screen: any ScreenCapturing, frozenImages: [Display.ID: CGImage]?,
    showsHint: Bool
  ) {
    showsCrosshair = settings[.showsCrosshair]
    showsMagnifier = settings[.showsMagnifier]
    hint = showsHint ? "Drag to capture – Esc to cancel" : nil
    self.frozenImages = frozenImages
    self.screen = screen
  }

  /// The image to cover `display` with, or `nil` when the user should see the display itself.
  public func frozenImage(of display: Display) -> CGImage? {
    frozenImages?[display.id]
  }

  /// The images of the whole display that the magnifier enlarges, newest last. Each one replaces
  /// the one before. They have what the user would capture, so Cropt's own windows are not there.
  public func magnifierImages(of display: Display) -> AsyncThrowingStream<CGImage, any Error> {
    guard frozenImages != nil else {
      return screen.frames(
        of: AreaSelection(display: display, rect: CGRect(origin: .zero, size: display.size)))
    }
    let image = frozenImage(of: display)
    return AsyncThrowingStream { continuation in
      if let image { continuation.yield(image) }
      continuation.finish()
    }
  }
}
