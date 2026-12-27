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
  let pins = InMemoryPins()
  let saveFolders: InMemorySaveFolders
  let settingsWindow = InMemorySettingsWindow()
  let editorWindows = InMemoryEditorWindows()
  let clock = InMemoryClock()
  let scrollingControls = InMemoryScrollingControls()
  let selfTimer = InMemorySelfTimer()
  let shortcuts = InMemoryShortcuts()
  let keyboard = InMemoryKeyboard()
  let namePrompt = InMemoryNamePrompt()
  let controller: AppController

  init(
    screen: InMemoryScreen = InMemoryScreen(), clipboard: InMemoryClipboard? = nil,
    temporaryFiles: InMemoryTemporaryFiles? = nil, saveFolders: InMemorySaveFolders? = nil,
    settings: InMemorySettings? = nil, tallestScrollingCapture: Int = 60_000
  ) {
    let clipboard = clipboard ?? InMemoryClipboard()
    self.clipboard = clipboard
    let saveFolders = saveFolders ?? InMemorySaveFolders()
    self.saveFolders = saveFolders
    controller = AppController(
      application: application, screen: screen, areaSelector: user, windowSelector: user,
      scrollingControls: scrollingControls, selfTimer: selfTimer, clipboard: clipboard,
      quickAccess: quickAccess, pins: pins,
      temporaryFiles: temporaryFiles ?? InMemoryTemporaryFiles(), saveFolders: saveFolders,
      settingsStore: settings ?? InMemorySettings(), settingsWindow: settingsWindow,
      editorWindows: editorWindows, clock: clock, messages: user, shortcutRegistrar: shortcuts,
      keyboard: keyboard, namePrompt: namePrompt, tallestScrollingCapture: tallestScrollingCapture)
  }

  /// Lets the user capture `rect` of `display`.
  func capture(
    _ rect: CGRect = CGRect(x: 0, y: 0, width: 10, height: 10),
    on display: Display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1)
  ) async {
    user.selection = AreaSelection(display: display, rect: rect)
    await controller.perform(.captureArea)
  }

  /// Saves from the newest Thumbnail.
  func saveNewestThumbnail() async throws {
    let newest = try #require(quickAccess.thumbnails.last)
    await controller.perform(.save, on: newest.id)
  }

  /// Opens the Editor from the newest Thumbnail.
  func editNewestThumbnail() async throws -> Editor {
    let newest = try #require(quickAccess.thumbnails.last)
    await controller.perform(.edit, on: newest.id)
    return try #require(editorWindows.open.last)
  }

  /// Copies from the newest Thumbnail and reads the clipboard, as the app that pastes would.
  func copyNewestThumbnail() async throws -> CGImage {
    let newest = try #require(quickAccess.thumbnails.last)
    await controller.perform(.copy, on: newest.id)
    return try KnownImage.decode(try #require(clipboard.png))
  }
}
