import AppKit
import CroptCore

/// Connects CroptCore to macOS when the app starts.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let application: NSApplication
  private let quickAccess = QuickAccessStack()
  private let pinWindows = PinWindows()
  private let settingsWindow: SettingsWindow
  private let globalShortcuts: GlobalShortcuts
  private let controller: AppController
  private var menuBarIcon: MenuBarIcon?

  init(application: NSApplication) {
    self.application = application
    let settingsWindow = SettingsWindow(application: application)
    self.settingsWindow = settingsWindow
    let hotKeys = HotKeys()
    let globalShortcuts = GlobalShortcuts(hotKeys: hotKeys)
    self.globalShortcuts = globalShortcuts
    self.controller = AppController(
      application: RunningApplication(application),
      screen: DisplayScreen(),
      areaSelector: AreaSelectionOverlay(),
      windowSelector: WindowSelectionOverlay(),
      scrollingControls: ScrollingControls(),
      selfTimer: SelfTimerPanel(hotKeys: hotKeys),
      clipboard: Clipboard(.general),
      quickAccess: quickAccess,
      pins: pinWindows,
      temporaryFiles: TemporaryFolder(),
      saveFolders: SaveFolders(application: application),
      settingsStore: SettingsStore(.standard),
      settingsWindow: settingsWindow,
      clock: SystemClock(),
      messages: MessageWindow(application: application),
      shortcutRegistrar: globalShortcuts,
      keyboard: Keyboard())
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Cropt is always light with dark text, whatever the system theme.
    application.appearance = NSAppearance(named: .aqua)
    application.mainMenu = makeMainMenu()
    settingsWindow.makeTabs = { [controller] in settingsTabs(for: controller) }
    quickAccess.handlers = ThumbnailHandlers(
      perform: { [weak self] action, id in
        Task { await self?.controller.perform(action, on: id) }
      },
      fileForDragging: { [weak self] in self?.controller.fileForDragging($0) })
    pinWindows.controller = controller
    menuBarIcon = MenuBarIcon(items: { [controller] in controller.menuItems }) { [weak self] in
      self?.perform($0)
    }
    globalShortcuts.perform = { [weak self] in self?.perform($0) }
    Task { await controller.start() }
  }

  /// macOS calls this when the user opens Cropt while it is already running.
  func applicationShouldHandleReopen(
    _ application: NSApplication, hasVisibleWindows: Bool
  ) -> Bool {
    perform(.openSettings)
    return false
  }

  func applicationWillTerminate(_ notification: Notification) {
    controller.stop()
  }

  private func perform(_ command: AppCommand) {
    // The user has to answer an open message first.
    guard application.modalWindow == nil else { return }
    Task { await controller.perform(command) }
  }
}
