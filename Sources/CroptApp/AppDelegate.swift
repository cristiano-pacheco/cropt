import AppKit
import CroptCore

/// Connects CroptCore to macOS when the app starts.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let application: NSApplication
  private let quickAccess = QuickAccessStack()
  private let pinWindows = PinWindows()
  private let menuBarIcon: MenuBarIcon
  private let settingsWindow: SettingsWindow
  private let editorWindows: EditorWindows
  private let boardWindows: BoardWindows
  private let globalShortcuts: GlobalShortcuts
  private let controller: AppController
  private let freshStart: FreshStart

  init(application: NSApplication, system: SystemAccess) {
    self.application = application
    let menuBarIcon = MenuBarIcon(menuBar: system.menuBar)
    self.menuBarIcon = menuBarIcon
    let settingsWindow = SettingsWindow(application: application)
    self.settingsWindow = settingsWindow
    let editorWindows = EditorWindows(application: application)
    self.editorWindows = editorWindows
    let boardWindows = BoardWindows(application: application)
    self.boardWindows = boardWindows
    let globalShortcuts = GlobalShortcuts(hotKeys: system.hotKeys)
    self.globalShortcuts = globalShortcuts
    let controller = AppController(
      application: RunningApplication(application),
      screen: system.screen,
      areaSelector: AreaSelectionOverlay(),
      windowSelector: WindowSelectionOverlay(
        windows: system.windows, pointer: system.pointer),
      scrollingControls: ScrollingControls(),
      selfTimer: SelfTimerPanel(hotKeys: system.hotKeys),
      clipboard: Clipboard(system.pasteboard),
      quickAccess: quickAccess,
      pins: pinWindows,
      temporaryFiles: system.temporaryFiles,
      saveFolders: system.saveFolders,
      settingsStore: system.settings,
      settingsWindow: settingsWindow,
      editorWindows: editorWindows,
      boardWindow: boardWindows,
      imageFiles: system.imageFiles,
      clock: system.clock,
      messages: system.messages,
      shortcutRegistrar: globalShortcuts,
      keyboard: Keyboard(),
      namePrompt: system.namePrompt,
      menuBar: menuBarIcon,
      sounds: system.sounds,
      loginItem: system.loginItem)
    self.controller = controller
    freshStart = FreshStart(
      clock: system.clock,
      mayStartAgain: {
        guard !application.hasOpenWindow else { return false }
        // A window can open while this waits.
        return await controller.isAtRest() && !application.hasOpenWindow
      },
      startAgain: system.startAgain)
    super.init()
    // Every use of Cropt shows or closes a window.
    for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(windowsChanged), name: name, object: nil)
    }
  }

  @objc private func windowsChanged(_ notification: Notification) {
    // The icon in the menu bar is a window too, and macOS hides and shows it all day.
    if let window = notification.object as? NSWindow, window.isOfCropt { freshStart.wasUsed() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Cropt is always light with dark text, whatever the system theme.
    application.appearance = NSAppearance(named: .aqua)
    application.mainMenu = makeMainMenu()
    settingsWindow.makeTabs = { [controller] in settingsTabs(for: controller) }
    quickAccess.handlers = ThumbnailHandlers(
      perform: { [weak self] action, id in
        let inverts = Self.isOptionDown
        Task { await self?.controller.perform(action, on: id, invertsClosing: inverts) }
      },
      bringBack: { [weak self] in self?.perform(.bringBack($0)) },
      holdReceipt: { [weak self] in self?.controller.holdReceipt($0, isHeld: $1) },
      prepareForDragging: { [weak self] id in
        Task { await self?.controller.prepareForDragging(id) }
      },
      fileForDragging: { [weak self] in self?.controller.fileForDragging($0) },
      dragEnded: { [weak self] id, wasTaken in
        Task {
          if wasTaken {
            await self?.controller.fileWasDropped(id)
          } else {
            await self?.controller.dragWasCancelled(id)
          }
        }
      })
    editorWindows.handlers = EditorHandlers(
      perform: { [weak self] action, editor in
        let inverts = Self.isOptionDown
        Task { await self?.controller.perform(action, in: editor, invertsClosing: inverts) }
      },
      focusChanged: { [controller, editorWindows] editor in
        Task {
          // Asks now, because tasks can run in another order than they were made.
          await controller.editor(editor, hasFocus: editorWindows.hasFocus(editor))
        }
      },
      prepareForDragging: { [weak self] editor in
        Task { await self?.controller.prepareForDragging(from: editor) }
      },
      fileForDragging: { [weak self] in self?.controller.fileForDragging(from: $0) },
      dragEnded: { [weak self] editor, wasTaken in
        Task {
          if wasTaken {
            await self?.controller.fileWasDropped(from: editor)
          } else {
            await self?.controller.dragWasCancelled(from: editor)
          }
        }
      })
    boardWindows.perform = { [weak self] action in
      Task { await self?.controller.perform(action) }
    }
    boardWindows.dragOut = DragOutHandlers(
      prepare: { [weak self] in Task { await self?.controller.prepareBoardForDragging() } },
      fileForDragging: { [weak self] in self?.controller.fileForDraggingBoard() },
      dragEnded: { [weak self] wasTaken in
        Task {
          if wasTaken {
            await self?.controller.boardWasDropped()
          } else {
            await self?.controller.boardDragWasCancelled()
          }
        }
      })
    boardWindows.dropCapture = { [weak self] id in
      Task { await self?.controller.dropOnBoard(id) }
    }
    boardWindows.drop = { [weak self] images in
      // Not a plain `Task`, which starts later: another app writes its files only during the drop.
      Task.immediate { await self?.controller.dropOnBoard(images) }
    }
    pinWindows.controller = controller
    menuBarIcon.groups = { [controller] in controller.menuGroups }
    menuBarIcon.perform = { [weak self] in self?.perform($0) }
    globalShortcuts.perform = { [weak self] in self?.perform($0) }
    // After a start by itself, nobody is waiting for a window either.
    let atLogin = LoginItem.didOpenCropt || NSApplication.takeStartedAgain()
    Task { await controller.start(atLogin: atLogin) }
  }

  /// macOS calls this when the user opens Cropt while it is already running.
  func applicationShouldHandleReopen(
    _ application: NSApplication, hasVisibleWindows: Bool
  ) -> Bool {
    perform(.openAgain)
    return false
  }

  /// macOS calls this for every way to quit, also when the user logs out.
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard controller.needsTimeToQuit else { return .terminateNow }
    Task { sender.reply(toApplicationShouldTerminate: await controller.mayQuit()) }
    return .terminateLater
  }

  func applicationWillTerminate(_ notification: Notification) {
    controller.stop()
  }

  /// Whether the user clicked with ⌥, which does the opposite of closing or staying open.
  private static var isOptionDown: Bool {
    NSApp.currentEvent?.modifierFlags.contains(.option) == true
  }

  private func perform(_ command: AppCommand) {
    // The user has to answer an open message first.
    guard application.modalWindow == nil else { return }
    Task { await controller.perform(command) }
  }
}
