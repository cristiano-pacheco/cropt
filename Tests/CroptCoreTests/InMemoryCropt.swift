import CoreGraphics
import CroptCore
import Testing

/// A whole Cropt in memory: the controller and everything macOS would give it.
@MainActor
struct InMemoryCropt {
  let application = InMemoryApplication()
  let user = ScriptedUser()
  let clipboard: InMemoryClipboard
  let quickAccess = InMemoryQuickAccess()
  let scrollingControls = InMemoryScrollingControls()
  let controller: AppController

  init(
    screen: InMemoryScreen = InMemoryScreen(), clipboard: InMemoryClipboard? = nil,
    temporaryFiles: InMemoryTemporaryFiles? = nil, tallestScrollingCapture: Int = 60_000
  ) {
    let clipboard = clipboard ?? InMemoryClipboard()
    self.clipboard = clipboard
    controller = AppController(
      application: application, screen: screen, areaSelector: user,
      scrollingControls: scrollingControls, clipboard: clipboard, quickAccess: quickAccess,
      temporaryFiles: temporaryFiles ?? InMemoryTemporaryFiles(), messages: user,
      tallestScrollingCapture: tallestScrollingCapture)
  }

  /// Lets the user capture `rect` of `display`.
  func capture(
    _ rect: CGRect = CGRect(x: 0, y: 0, width: 10, height: 10),
    on display: Display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1)
  ) async {
    user.selection = AreaSelection(display: display, rect: rect)
    await controller.perform(.captureArea)
  }

  /// Copies from the newest Thumbnail and reads the clipboard, as the app that pastes would.
  func copyNewestThumbnail() async throws -> CGImage {
    let newest = try #require(quickAccess.thumbnails.last)
    await controller.perform(.copy, on: newest.id)
    return try KnownImage.decode(png: try #require(clipboard.png))
  }
}
