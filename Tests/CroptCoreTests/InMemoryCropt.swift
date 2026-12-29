import CoreGraphics
import CroptCore
import Testing

/// A whole Cropt in memory: the controller and everything macOS would give it.
///
/// Thumbnails and Editors stay open after a copy, a save or a drop, unlike by default, so that a test
/// can go on with them. `RecentlyClosedTests` tests the other way. Without `settings` of its own,
/// Editors start with Select. `EditorStartTests` tests what they really start with.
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
  let boardWindow = InMemoryBoardWindow()
  let imageFiles = InMemoryImageFiles()
  let clock = InMemoryClock()
  let scrollingControls = InMemoryScrollingControls()
  let selfTimer = InMemorySelfTimer()
  let shortcuts = InMemoryShortcuts()
  let keyboard = InMemoryKeyboard()
  let namePrompt = InMemoryNamePrompt()
  let menuBar = InMemoryMenuBar()
  let sounds = InMemorySounds()
  let loginItem: InMemoryLoginItem
  let controller: AppController

  init(
    screen: InMemoryScreen = InMemoryScreen(), clipboard: InMemoryClipboard? = nil,
    temporaryFiles: InMemoryTemporaryFiles? = nil, saveFolders: InMemorySaveFolders? = nil,
    settings: InMemorySettings? = nil, loginItem: InMemoryLoginItem? = nil,
    tallestScrollingCapture: Int = 60_000, closesAfterExport: Bool = false
  ) {
    let clipboard = clipboard ?? InMemoryClipboard()
    self.clipboard = clipboard
    let saveFolders = saveFolders ?? InMemorySaveFolders()
    self.saveFolders = saveFolders
    let loginItem = loginItem ?? InMemoryLoginItem()
    self.loginItem = loginItem
    controller = AppController(
      application: application, screen: screen, areaSelector: user, windowSelector: user,
      scrollingControls: scrollingControls, selfTimer: selfTimer, clipboard: clipboard,
      quickAccess: quickAccess, pins: pins,
      temporaryFiles: temporaryFiles ?? InMemoryTemporaryFiles(), saveFolders: saveFolders,
      settingsStore: settings ?? InMemorySettings(), settingsWindow: settingsWindow,
      editorWindows: editorWindows, boardWindow: boardWindow, imageFiles: imageFiles, clock: clock,
      messages: user, shortcutRegistrar: shortcuts,
      keyboard: keyboard, namePrompt: namePrompt, menuBar: menuBar, sounds: sounds,
      loginItem: loginItem, tallestScrollingCapture: tallestScrollingCapture)
    controller.settings[.closesAfterExport] = closesAfterExport
    if settings == nil { controller.settings.editorFixedTool = .select }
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
