import AppKit
import CroptCore

/// Connects CroptCore to macOS when the app starts.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let application: NSApplication
  private let quickAccess = QuickAccessStack()
  private let controller: AppController
  private var menuBarIcon: MenuBarIcon?
  private var globalShortcuts: GlobalShortcuts?

  init(application: NSApplication) {
    self.application = application
    self.controller = AppController(
      application: RunningApplication(application),
      screen: DisplayScreen(),
      areaSelector: AreaSelectionOverlay(),
      scrollingControls: ScrollingControls(),
      clipboard: Clipboard(.general),
      quickAccess: quickAccess,
      temporaryFiles: TemporaryFolder(),
      messages: MessageWindow(application: application))
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Cropt is always light with dark text, whatever the system theme.
    application.appearance = NSAppearance(named: .aqua)
    quickAccess.handlers = ThumbnailHandlers(
      buttons: controller.thumbnailButtons,
      perform: { [weak self] action, id in
        Task { await self?.controller.perform(action, on: id) }
      },
      fileForDragging: { [weak self] in self?.controller.fileForDragging($0) })
    menuBarIcon = MenuBarIcon(items: controller.menuItems) { [weak self] in self?.perform($0) }
    globalShortcuts = GlobalShortcuts(controller.globalShortcuts) { [weak self] in
      self?.perform($0)
    }
    Task { await controller.start() }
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
