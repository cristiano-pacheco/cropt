import CoreGraphics
import Foundation

/// What Cropt needs from the running macOS application.
@MainActor
public protocol ApplicationControlling: AnyObject {
  /// Ends the application.
  func quit()
}

/// Something the user can ask Cropt to do.
public enum AppCommand: Equatable, Sendable {
  /// Let the user drag a rectangle and capture that part of the screen.
  case captureArea
  /// Like `captureArea`, with a Self-Timer between choosing and capturing.
  case captureAreaWithSelfTimer
  /// Let the user click a window and capture that window alone.
  case captureWindow
  /// Like `captureWindow`, with a Self-Timer between choosing and capturing.
  case captureWindowWithSelfTimer
  /// Let the user drag a rectangle and scroll what is under it, and capture all of it.
  case captureScrolling
  /// Bring a Capture back from Recently Closed.
  case bringBack(Thumbnail.ID)
  /// Forget every Capture in Recently Closed.
  case clearRecentlyClosed
  /// Bring the window of an open Editor to the front.
  case showEditor(Editor.ID)
  /// Open the Board, or bring it to the front.
  case openBoard
  /// Open the Board with every open Capture on it.
  case addAllToBoard
  /// Open the settings window.
  case openSettings
  /// What to do when the user opens Cropt while it is already running.
  case openAgain
  /// End the application.
  case quit
}

/// One line of the menu bar menu.
public struct AppMenuItem: Equatable, Sendable {
  /// The text the user reads.
  public let title: String
  /// The keys shown beside the title, or `nil` when it has none. They also choose the item while
  /// the menu is open.
  public let shortcut: Shortcut?
  /// The name of the SF Symbol before the title, or `nil`.
  public let symbol: String?
  /// A small picture before the title, or `nil`.
  public let picture: CGImage?
  /// What happens when the user chooses the item, or `nil` when it opens `submenu`.
  public let command: AppCommand?
  /// The items of the menu that opens beside this one, or none.
  public let submenu: [AppMenuItem]
  /// What the tooltip says, or `nil` when the title says it all.
  public let help: String?

  init(
    title: String, shortcut: Shortcut? = nil, symbol: String? = nil, picture: CGImage? = nil,
    command: AppCommand? = nil, submenu: [AppMenuItem] = [], help: String? = nil
  ) {
    self.title = title
    self.shortcut = shortcut
    self.symbol = symbol
    self.picture = picture
    self.command = command
    self.submenu = submenu
    self.help = help
  }
}

/// Decides what Cropt does.
///
/// The app target draws what this type describes and tells it what the user chose. Everything it
/// needs from macOS arrives through `init`, so tests can pass in-memory versions.
@MainActor
public final class AppController {
  /// What the user chose in the settings window.
  public let settings: AppSettings
  /// The global shortcuts, and how the user changes them.
  public let shortcuts: CaptureShortcuts
  /// Whether Cropt starts at login, and how the user changes it.
  public let startAtLogin: StartAtLogin
  /// The only Board.
  public let board: Board

  private let application: any ApplicationControlling
  private let screen: any ScreenCapturing
  private let areaSelector: any AreaSelecting
  private let windowSelector: any WindowSelecting
  private let scrollingControls: any ScrollingControlsPresenting
  private let selfTimer: any SelfTimerPresenting
  private let settingsWindow: any SettingsPresenting
  private let clock: any Timekeeping
  private let messages: any MessagePresenting
  private let menuBar: any MenuBarPresenting
  private let sounds: any SoundPlaying
  private let names: ExportNames
  private let saver: ExportSaver
  private let files: OutgoingFiles
  private let running = RunningWork()
  private let editors: OpenEditors
  private let pinBoard: PinBoard
  private let quickAccess: QuickAccess
  private let boardWindow: any BoardPresenting
  private let boardIntake: BoardIntake
  private let boardSharing: BoardSharing
  private let tallestScrollingCapture: Int
  private var isCapturing = false
  /// Whether there is a new image that Quick Access does not have yet, also while the user still
  /// scrolls. Quitting would lose it.
  private var hasNewImage = false
  /// Whether the user already agreed to quit, so nothing is asked twice.
  private var isQuitting = false

  /// Creates a controller that reaches macOS only through these parameters.
  ///
  /// `tallestScrollingCapture` is in pixels. JPEG files cannot be taller than 65,535 pixels.
  public init(
    application: any ApplicationControlling,
    screen: any ScreenCapturing,
    areaSelector: any AreaSelecting,
    windowSelector: any WindowSelecting,
    scrollingControls: any ScrollingControlsPresenting,
    selfTimer: any SelfTimerPresenting,
    clipboard: any ClipboardWriting & ClipboardReading,
    quickAccess: any QuickAccessPresenting,
    pins: any PinPresenting,
    temporaryFiles: any TemporaryFileStoring,
    saveFolders: any SaveFolderAccessing,
    settingsStore: any SettingsStoring,
    settingsWindow: any SettingsPresenting,
    editorWindows: any EditorPresenting,
    boardWindow: any BoardPresenting,
    imageFiles: any ImageFileAccessing,
    clock: any Timekeeping,
    messages: any MessagePresenting,
    shortcutRegistrar: any GlobalShortcutRegistering,
    keyboard: any KeyboardReading,
    namePrompt: any NameAsking,
    menuBar: any MenuBarPresenting,
    sounds: any SoundPlaying,
    loginItem: any LoginItemControlling,
    tallestScrollingCapture: Int = 60_000
  ) {
    self.application = application
    self.screen = screen
    self.areaSelector = areaSelector
    self.windowSelector = windowSelector
    self.scrollingControls = scrollingControls
    self.selfTimer = selfTimer
    self.settingsWindow = settingsWindow
    self.clock = clock
    self.messages = messages
    self.menuBar = menuBar
    self.sounds = sounds
    self.startAtLogin = StartAtLogin(loginItem: loginItem, messages: messages)
    let settings = AppSettings(store: settingsStore)
    self.settings = settings
    self.board = Board(settings: settings)
    self.shortcuts = CaptureShortcuts(
      settings: settings, registrar: shortcutRegistrar, keyboard: keyboard)
    let kept = KeptImages()
    let names = ExportNames(settings: settings, clock: clock, prompt: namePrompt)
    self.names = names
    self.saver = ExportSaver(
      folders: saveFolders, settings: settings, names: names, messages: messages,
      kept: kept)
    let files = OutgoingFiles(
      temporaryFiles, clipboard: clipboard, names: names, settings: settings, messages: messages,
      clock: clock, kept: kept)
    self.files = files
    let copier = ExportCopier(
      clipboard: clipboard, files: files, settings: settings, messages: messages, kept: kept)
    let editors = OpenEditors(
      windows: editorWindows, messages: messages, settings: settings)
    self.editors = editors
    let pinBoard = PinBoard(presenter: pins, messages: messages, kept: kept)
    self.pinBoard = pinBoard
    let boardIntake = BoardIntake(
      board: board, window: boardWindow, files: imageFiles, clipboard: clipboard,
      temporaryFiles: temporaryFiles, messages: messages)
    self.boardIntake = boardIntake
    self.quickAccess = QuickAccess(
      presenter: quickAccess, settings: settings, copier: copier, saver: saver,
      pinBoard: pinBoard, editors: editors, messages: messages, files: files, running: running,
      kept: kept, boardIntake: boardIntake,
      clock: clock)
    self.boardWindow = boardWindow
    boardSharing = BoardSharing(
      board: board, copier: copier, saver: saver, files: files, settings: settings,
      messages: messages, running: running, kept: kept, clock: clock)
    self.tallestScrollingCapture = tallestScrollingCapture
    settings.whenChanged = { [weak self] in self?.applySettings() }
  }

  /// Gets Cropt ready. Call it once, when the application opens.
  ///
  /// Starts listening for the global shortcuts and deletes the temporary files that the last quit
  /// left behind. With the menu bar icon hidden, it also opens the settings, because nothing else
  /// would show that Cropt is open. After a start `atLogin`, nobody is waiting for that.
  public func start(atLogin: Bool = false) async {
    menuBar.showsIcon = showsMenuBarIcon
    if !showsMenuBarIcon, !atLogin { settingsWindow.showSettings() }
    // First, so the shortcuts work while a message below waits for an answer.
    let refusedShortcuts = shortcuts.start()
    await files.deleteAll()
    if let refusedShortcuts, await messages.present(refusedShortcuts) {
      settingsWindow.showSettings()
    }
  }

  /// Cleans up. Call it when the application is about to quit.
  public func stop() {
    files.deleteAtQuit()
  }

  /// The menu bar menu, from top to bottom. A line separates the groups, and none is empty.
  public var menuGroups: [[AppMenuItem]] {
    let captures = [false, true].map { usesSelfTimer in
      CaptureStart.allCases.filter { $0.usesSelfTimer == usesSelfTimer }.map { start in
        AppMenuItem(
          title: start.title, shortcut: shortcuts.menuShortcut(for: start), symbol: start.symbol,
          command: start.command)
      }
    }
    let settings = AppMenuItem(
      title: "Settings…", shortcut: Shortcut(key: ",", modifiers: [.command]),
      symbol: "gearshape", command: .openSettings)
    let quit = AppMenuItem(
      title: "Quit Cropt", shortcut: Shortcut(key: "q", modifiers: [.command]), symbol: "power",
      command: .quit)
    let openBoard = AppMenuItem(
      title: "Open Board", symbol: "rectangle.3.group", command: .openBoard)
    let addAll = AppMenuItem(
      title: "Add All Captures to Board", symbol: "rectangle.stack.badge.plus",
      command: .addAllToBoard, help: ThumbnailAction.addAllToBoard.help)
    let board = quickAccess.hasOpenCaptures ? [openBoard, addAll] : [openBoard]
    let open = board + editors.menuItems + quickAccess.menuItems
    return captures + [open, [settings], [quit]]
  }

  /// Does what the user asked for, and returns when it is done.
  public func perform(_ command: AppCommand) async {
    switch command {
    case .captureArea:
      await captureArea()
    case .captureAreaWithSelfTimer:
      await captureArea(withSelfTimer: true)
    case .captureWindow:
      await captureWindow()
    case .captureWindowWithSelfTimer:
      await captureWindow(withSelfTimer: true)
    case .captureScrolling:
      await captureScrolling()
    case .bringBack(let id):
      quickAccess.bringBack(id)
    case .clearRecentlyClosed:
      quickAccess.clearRecentlyClosed()
    case .showEditor(let id):
      await quickAccess.showEditor(id)
    case .openBoard:
      if !boardWindow.isOpen { board.zoom(.fit) }
      boardWindow.show(board)
    case .addAllToBoard:
      await quickAccess.addAllToBoard()
    case .openSettings:
      settingsWindow.showSettings()
    case .openAgain:
      boardWindow.bringForwardIfOpen()
      editors.bringAllToFront()
      // Last, so the small settings window ends in front. With the menu bar icon hidden, there is
      // no other way to it.
      settingsWindow.showSettings()
    case .quit:
      await quit()
    }
  }

  private func captureArea(withSelfTimer: Bool = false) async {
    // Never on a Frozen Screen with a Self-Timer: the Capture shows the screen after the wait.
    let freezesScreen = settings[.freezesScreen] && !withSelfTimer
    await capture(
      { try await chooseArea(freezingScreen: freezesScreen) }, withSelfTimer: withSelfTimer
    ) { choice in
      let displayImage =
        if let frozenImage = choice.frozenImage { frozenImage } else {
          try await screen.image(of: choice.display)
        }
      guard let capture = Capture(of: choice.area, in: displayImage) else {
        throw ScreenCaptureError.failed
      }
      return capture
    }
  }

  private func captureWindow(withSelfTimer: Bool = false) async {
    await capture(windowSelector.selectWindow, withSelfTimer: withSelfTimer) { selection in
      let window = try await screen.image(
        of: selection.window, includesShadow: settings[.includesShadow])
      guard let trimmed = await window.image.trimmed() else { throw ScreenCaptureError.failed }
      return Capture(image: trimmed, pixelsPerPoint: window.pixelsPerPoint)
    }
  }

  private func captureScrolling() async {
    let session = ScrollingSession(
      screen: screen, controls: scrollingControls, tallestImage: tallestScrollingCapture,
      whenStarted: { [self] in hasNewImage = true })
    // Never on a Frozen Screen: the user scrolls what is there now, not what was there before.
    // Closes only after the image is ready, because a tall one takes a moment.
    await capture(
      { await areaSelector.selectArea(with: selectionAids(frozenImages: nil)) },
      take: { try await session.capture($0) },
      whenDone: { scrollingControls.close() })
  }

  /// Lets the user choose with `select`, captures the choice with `take` and does the After-Capture
  /// Actions, on the display of the choice. `take` returns `nil` when the user cancels.
  /// With `withSelfTimer`, it waits between the two, and the user can cancel the wait.
  /// `whenDone` runs once the image is ready or nothing was captured, before any message.
  private func capture<Selection: SelectionOnDisplay>(
    _ select: () async throws -> Selection?, withSelfTimer: Bool = false,
    take: (Selection) async throws -> Capture?, whenDone: () -> Void = {}
  ) async {
    // One at a time: a second shortcut press must not open another selection. During a Self-Timer,
    // that selection would cover what the user is preparing, so the Self-Timer goes on.
    guard !isCapturing else { return }
    isCapturing = true
    // Read now: changing the settings during the selection must not lose this Capture.
    let actions = settings[.afterCaptureActions]
    let new = await newCapture(
      select, withSelfTimer: withSelfTimer, take: take, whenDone: whenDone, for: actions)
    // The next Capture can start during a slow save.
    isCapturing = false
    // Nothing waits between here and `quickAccess.run`, which takes over.
    hasNewImage = false
    if let new { await quickAccess.run(actions, on: new.thumbnail, display: new.display) }
  }

  /// The part of `capture` that only one Capture at a time can be in. Returns `nil` when there is
  /// no Capture. The user was told why, unless the user cancelled.
  private func newCapture<Selection: SelectionOnDisplay>(
    _ select: () async throws -> Selection?, withSelfTimer: Bool,
    take: (Selection) async throws -> Capture?, whenDone: () -> Void,
    for actions: Set<AfterCaptureAction>
  ) async -> NewCapture? {
    guard screen.hasPermission else {
      await askForPermission()
      return nil
    }
    guard !actions.isEmpty else {
      if await messages.present(.captureWouldBeLost) { settingsWindow.showSettings() }
      return nil
    }
    do {
      guard let selection = try await select() else { return nil }
      if withSelfTimer {
        let timer = SelfTimer(
          seconds: settings[.selfTimerSeconds], clock: clock, presenter: selfTimer)
        guard await timer.run(on: selection.display) else { return nil }
      }
      let display = selection.display
      var thumbnail: Thumbnail
      do {
        defer { whenDone() }
        guard let capture = try await take(selection) else { return nil }
        hasNewImage = true  // A Scrolling Capture did this earlier.
        thumbnail = try await quickAccess.makeThumbnail(of: capture, takenAt: clock.now)
      }
      if settings[.playsSounds] { sounds.playCaptureSound() }
      thumbnail.original.info.name = await names.askForName(of: thumbnail.original.info)
      return NewCapture(thumbnail: thumbnail, display: display)
    } catch ScreenCaptureError.permissionDenied {
      await askForPermission()
    } catch ScreenCaptureError.windowGone {
      _ = await messages.present(.windowGone)
    } catch {
      _ = await messages.present(.captureFailed)
    }
    return nil
  }

  /// Lets the user choose what an Area Capture shows, on a Frozen Screen with `freezesScreen`.
  /// The images of the other displays are gone when this returns.
  private func chooseArea(freezingScreen freezesScreen: Bool) async throws -> AreaChoice? {
    let aids = selectionAids(
      frozenImages: freezesScreen ? try await screen.imagesOfAllDisplays() : nil)
    guard let area = await areaSelector.selectArea(with: aids) else { return nil }
    let frozenImage = aids.frozenImage(of: area.display)
    // A live image would not be what the user saw, so a missing one is a failure.
    guard !freezesScreen || frozenImage != nil else { throw ScreenCaptureError.failed }
    return AreaChoice(area: area, frozenImage: frozenImage)
  }

  /// How many selections explain themselves.
  private static let selectionHints = 3

  private func selectionAids(frozenImages: [Display.ID: CGImage]?) -> SelectionAids {
    let showsHint = settings[.selectionHintsShown] < Self.selectionHints
    if showsHint { settings[.selectionHintsShown] += 1 }
    return SelectionAids(
      settings: settings, screen: screen, frozenImages: frozenImages, showsHint: showsHint)
  }

  // MARK: Settings

  /// Makes what is on screen follow the settings.
  private func applySettings() {
    menuBar.showsIcon = showsMenuBarIcon
    quickAccess.applySettings()
  }

  /// Whether the user wants the Cropt icon in the menu bar.
  public var showsMenuBarIcon: Bool { settings[.showsMenuBarIcon] }

  /// Shows or hides the icon in the menu bar. The first time, it explains how to open Cropt without
  /// it, and the user can still keep it.
  public func changeMenuBarIcon(isShown: Bool) async {
    if !isShown, !settings[.knowsHiddenIcon] {
      guard await messages.present(.hidingMenuBarIcon) else { return }
      settings[.knowsHiddenIcon] = true
    }
    settings[.showsMenuBarIcon] = isShown
  }

  /// Asks the user where to save captures from now on.
  public func chooseSaveFolder() async {
    _ = await saver.chooseFolder()
  }

  /// What the file would be called if the user captured on a Retina display and saved now.
  public var exampleFileName: String {
    names.example.numbered(1)
  }

  // MARK: Pins

  /// Does what the user asked for with one Pin, and returns when it is done.
  public func perform(_ action: PinAction, on id: Pin.ID) async {
    await quickAccess.perform(action, on: id)
  }

  // MARK: Quick Access

  /// Does what the user asked for with one Thumbnail, and returns when it is done.
  ///
  /// A copy or save closes the Thumbnail when the setting says so. `invertsClosing` does the
  /// opposite this time.
  public func perform(
    _ action: ThumbnailAction, on id: Thumbnail.ID, invertsClosing: Bool = false
  ) async {
    await quickAccess.perform(action, on: id, invertsClosing: invertsClosing)
  }

  /// Keeps a Receipt on screen while the pointer is over it.
  public func holdReceipt(_ id: Thumbnail.ID, isHeld: Bool) {
    quickAccess.holdReceipt(id, isHeld: isHeld)
  }

  /// Gets the image ready, because a drag has to start at once and a large image takes a moment.
  /// Call it when the user is likely to drag.
  public func prepareForDragging(_ id: Thumbnail.ID) async {
    await quickAccess.prepareForDragging(id)
  }

  /// Writes the whole image to a temporary file that the user can drag into another app.
  ///
  /// The file exists until the Thumbnail closes, or longer if it was also copied or dropped.
  /// Returns `nil`, and tells the user, when it could not be written. When the drag ends,
  /// call `fileWasDropped` if another app took it, and `dragWasCancelled` if not.
  public func fileForDragging(_ id: Thumbnail.ID) -> URL? {
    // One that is not on screen cannot be dragged.
    quickAccess.isOnScreen(id) ? quickAccess.fileForDragging(id) : nil
  }

  /// Remembers that another app took the file from `fileForDragging`, and keeps it for 10 minutes.
  /// Then the Thumbnail closes, when the setting says so.
  public func fileWasDropped(_ id: Thumbnail.ID) async {
    files.fileWasDropped(from: .thumbnail(id))
    await quickAccess.fileWasDropped(id)
  }

  /// Remembers that a drag of the file from `fileForDragging` ended and no app took it. While a drag
  /// goes on, nothing closes the Thumbnail, because that deletes the file.
  public func dragWasCancelled(_ id: Thumbnail.ID) async {
    await quickAccess.dragWasCancelled(id)
  }

  // MARK: Editor

  /// Does what the user asked for with the image in `editor`, and returns when it is done.
  ///
  /// `invertsClosing` works as for a Thumbnail.
  public func perform(
    _ action: EditorAction, in editor: Editor, invertsClosing: Bool = false
  ) async {
    guard editors.hasWindow(editor) else { return }
    editor.applyCrop()
    editor.runningAction = action
    defer { if editor.runningAction == action { editor.runningAction = nil } }
    switch action {
    case .copy: await quickAccess.copy(editor.thumbnail, invertsClosing: invertsClosing)
    case .save: await quickAccess.save(editor.thumbnail, invertsClosing: invertsClosing)
    case .pin(let display):
      if await quickAccess.pin(editor.thumbnail, on: display) { editor.pinCount += 1 }
    case .close: await quickAccess.close(editor)
    }
  }

  /// Tells whether the user works in the window of `editor`: it has the keyboard, or lent it to a
  /// question, a panel or a popover of Cropt. In every other case its Thumbnail is on screen.
  /// Returns when that is so.
  public func editor(_ editor: Editor, hasFocus: Bool) async {
    await quickAccess.setFocus(of: editor, to: hasFocus)
  }

  /// Gets the edited image ready, because a drag has to start at once and a large image takes a
  /// moment. Call it when the user is likely to drag.
  public func prepareForDragging(from editor: Editor) async {
    await quickAccess.prepareForDragging(editor.thumbnail)
  }

  /// Writes the edited image to a temporary file that the user can drag into another app.
  ///
  /// The file exists until the Thumbnail closes, or longer if it was also copied or dropped.
  /// Returns `nil`, and tells the user, when it could not be written. When the drag ends,
  /// call `fileWasDropped` if another app took it, and `dragWasCancelled` if not.
  public func fileForDragging(from editor: Editor) -> URL? {
    guard editors.hasWindow(editor) else { return nil }
    editor.applyCrop()
    return quickAccess.fileForDragging(editor.thumbnail)
  }

  /// Remembers that another app took the file from `fileForDragging`, and keeps it for 10 minutes.
  public func fileWasDropped(from editor: Editor) async {
    await fileWasDropped(editor.thumbnail)
  }

  /// Remembers that a drag of the file from `fileForDragging` ended and no app took it.
  public func dragWasCancelled(from editor: Editor) async {
    await dragWasCancelled(editor.thumbnail)
  }

  // MARK: Board

  /// Does what the user asked for with the Board, and returns when it is done.
  public func perform(_ action: BoardAction) async {
    switch action {
    case .add: await boardIntake.chooseFiles()
    case .paste: await boardIntake.paste()
    case .copy:
      await boardSharing.copy()
      await quickAccess.deleteUnusedFiles()
    case .save: await boardSharing.save()
    }
  }

  /// Gets the image of the Board ready, because a drag has to start at once and a large image takes
  /// a moment. Call it when the user is likely to drag.
  public func prepareBoardForDragging() async {
    await boardSharing.prepareForDragging()
  }

  /// Writes all of the Board, as one image, to a temporary file that the user can drag into another
  /// app.
  ///
  /// Returns `nil` when the Board is empty, and also when the file could not be written. Then it
  /// tells the user. When the drag ends, call `boardWasDropped` if another app took the file, and
  /// `boardDragWasCancelled` if not.
  public func fileForDraggingBoard() -> URL? {
    boardSharing.fileForDragging()
  }

  /// Remembers that another app took the file from `fileForDraggingBoard`, and keeps it for 10
  /// minutes. The Board stays open.
  public func boardWasDropped() async {
    files.fileWasDropped(from: .board)
    await quickAccess.deleteUnusedFiles()
  }

  /// Deletes the file from `fileForDraggingBoard`, because no app took it.
  public func boardDragWasCancelled() async {
    files.boardDragWasCancelled()
    await quickAccess.deleteUnusedFiles()
  }

  /// Adds the images that the user dropped on the Board, in this order. Tells the user which ones
  /// could not be read. Returns when all are there.
  public func dropOnBoard(_ images: [IncomingImage]) async {
    await boardIntake.add(images)
  }

  /// Puts a copy of one Capture on the Board, after the user dropped its image there from the
  /// Thumbnail or the Editor.
  ///
  /// This is no drop into another app. When the drag ends, call `dragWasCancelled`, not
  /// `fileWasDropped`: the file is not used, because it follows the user's Export options.
  public func dropOnBoard(_ id: Thumbnail.ID) async {
    await quickAccess.addToBoard(id)
  }

  // MARK: Quitting

  /// Whether Cropt has to wait for `mayQuit` before it ends. When not, it can end at once.
  public var needsTimeToQuit: Bool {
    !isQuitting && (!running.isEmpty || unkeptCaptures > 0 || boardSharing.wouldBeLost)
  }

  /// Whether a new start of Cropt would take nothing from the user: no Capture, also in a Pin or in
  /// Recently Closed, nothing on the Board or to undo there, no file that another app may still
  /// read, and nothing going on. Whether a window is open, only the app knows.
  public func isAtRest() async -> Bool {
    await quickAccess.deleteUnusedFiles()
    return !isCapturing && !hasNewImage && running.isEmpty && quickAccess.isEmpty
      && pinBoard.ids.isEmpty && board.isUntouched && files.isEmpty
  }

  /// Waits for the running copies, saves and After-Capture Actions, so nothing is cut short. Then
  /// it asks once about all images that are nowhere else, also those edited after they left Cropt,
  /// and about the Board.
  /// Returns whether Cropt may end now.
  ///
  /// When something fails, the user was told and Cropt stays open, because its image is nowhere
  /// else.
  public func mayQuit() async -> Bool {
    guard await running.finishAll() else { return false }
    let (captures, board) = (unkeptCaptures, boardSharing.wouldBeLost)
    if captures > 0 || board {
      guard await messages.present(.quittingLoses(captures: captures, board: board)) else {
        return false
      }
      // A save can start while the user reads the question.
      guard await running.finishAll() else { return false }
    }
    isQuitting = true
    return true
  }

  /// How many Captures quitting would lose. A Capture can be in several places, such as a Thumbnail
  /// and a Pin, and counts once.
  private var unkeptCaptures: Int {
    quickAccess.unkeptCaptures.union(pinBoard.unkeptCaptures).union(files.unkeptCaptures).count
      + (hasNewImage ? 1 : 0)
  }

  private func quit() async {
    if await mayQuit() { application.quit() }
  }

  // MARK: Permission

  private func askForPermission() async {
    if await messages.present(.permissionNeeded) {
      screen.openPermissionSettings()
    }
  }
}

/// What the user chose for an Area Capture.
private struct AreaChoice: SelectionOnDisplay {
  let area: AreaSelection
  /// What the display of the area showed when the user started, or `nil` without Frozen Screen.
  let frozenImage: CGImage?

  var display: Display { area.display }
}

/// A Capture that is ready for the After-Capture Actions.
private struct NewCapture {
  /// Not in the stack yet.
  let thumbnail: Thumbnail
  let display: Display
}
