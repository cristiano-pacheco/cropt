import AppKit
import CroptCore

/// The parts of macOS that belong to the user, or that the user would notice.
///
/// The end-to-end tests give their own, so they never touch the user's things. Everything else in
/// the app is the same in the tests.
@MainActor
struct SystemAccess {
  let screen: any ScreenCapturing
  /// The windows on screen, from front to back.
  let windows: () -> [ScreenWindow]
  /// Where the pointer is, from the top left corner of the main display.
  let pointer: () -> CGPoint?
  let pasteboard: NSPasteboard
  let temporaryFiles: any TemporaryFileStoring
  let saveFolders: any SaveFolderAccessing
  let imageFiles: any ImageFileAccessing
  let settings: any SettingsStoring
  let clock: any Timekeeping
  let messages: any MessagePresenting
  let namePrompt: any NameAsking
  let hotKeys: any HotKeyListening
  let menuBar: any MenuBarPlacing
  let sounds: any SoundPlaying
  let loginItem: any LoginItemControlling
  /// Opens another Cropt and ends this one. Returns when macOS refuses.
  let startAgain: () async -> Void
}

extension SystemAccess {
  /// What the user gets. `application` shows the questions.
  static func real(for application: NSApplication) -> SystemAccess {
    SystemAccess(
      screen: DisplayScreen(),
      windows: WindowList.windows,
      pointer: { CGEvent(source: nil)?.location },
      pasteboard: .general,
      temporaryFiles: TemporaryFolder(),
      saveFolders: SaveFolders(application: application),
      imageFiles: ImageFiles(application: application),
      settings: SettingsStore(.standard),
      clock: SystemClock(),
      messages: MessageWindow(application: application),
      namePrompt: NamePrompt(application: application),
      hotKeys: HotKeys(),
      menuBar: SystemMenuBar(),
      sounds: Sounds(),
      loginItem: LoginItem(),
      startAgain: { await application.startAgain() })
  }
}
