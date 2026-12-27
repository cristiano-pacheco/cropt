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
  /// Bring the window of an open Editor to the front.
  case showEditor(Editor.ID)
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
  /// What happens when the user chooses the item.
  public let command: AppCommand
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

  private let application: any ApplicationControlling
  private let screen: any ScreenCapturing
  private let areaSelector: any AreaSelecting
  private let windowSelector: any WindowSelecting
  private let scrollingControls: any ScrollingControlsPresenting
  private let selfTimer: any SelfTimerPresenting
  private let quickAccess: any QuickAccessPresenting
  private let temporaryFiles: any TemporaryFileStoring
  private let settingsWindow: any SettingsPresenting
  private let clock: any Timekeeping
  private let messages: any MessagePresenting
  private let menuBar: any MenuBarPresenting
  private let sounds: any SoundPlaying
  private let names: ExportNames
  private let saver: ExportSaver
  private let copier: ExportCopier
  private let editors: OpenEditors
  private let clipboard: any ClipboardWriting
  private let outgoingFiles: OutgoingFiles
  private let pinBoard: PinBoard
  private let tallestScrollingCapture: Int
  private var isCapturing = false
  /// Whether the user already agreed to quit, so nothing is asked twice.
  private var isQuitting = false

  /// The Thumbnails on screen, oldest first.
  private var thumbnails: [Thumbnail] = []
  /// Where the stack is: the display of the newest Capture.
  private var quickAccessDisplay: Display?
  /// How the stack was last shown.
  private var quickAccessLayout: QuickAccessLayout?
  private var nextThumbnailNumber = 1
  /// The Thumbnails whose Capture is in an Editor. They are not on screen until it closes, because
  /// they would give away the unedited image.
  private var beingEdited: Set<Thumbnail.ID> = []
  /// The Thumbnails whose image is being made ready for a drag.
  private var preparingForDragging: Set<Thumbnail.ID> = []
  private var runningSaves: [Thumbnail.ID: Task<Bool, Never>] = [:]
  /// The After-Capture Actions that have not ended, and whether all of them worked.
  private var runningActions: [Thumbnail.ID: Task<Bool, Never>] = [:]
  /// The Thumbnails the user closed during a save or an After-Capture Action.
  private var closeWhenSafe: Set<Thumbnail.ID> = []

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
    clipboard: any ClipboardWriting,
    quickAccess: any QuickAccessPresenting,
    pins: any PinPresenting,
    temporaryFiles: any TemporaryFileStoring,
    saveFolders: any SaveFolderAccessing,
    settingsStore: any SettingsStoring,
    settingsWindow: any SettingsPresenting,
    editorWindows: any EditorPresenting,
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
    self.quickAccess = quickAccess
    self.temporaryFiles = temporaryFiles
    self.settingsWindow = settingsWindow
    self.clock = clock
    self.messages = messages
    self.menuBar = menuBar
    self.sounds = sounds
    self.startAtLogin = StartAtLogin(loginItem: loginItem, messages: messages)
    let settings = AppSettings(store: settingsStore)
    self.settings = settings
    self.shortcuts = CaptureShortcuts(
      settings: settings, registrar: shortcutRegistrar, keyboard: keyboard)
    let names = ExportNames(settings: settings, clock: clock, prompt: namePrompt)
    self.names = names
    self.saver = ExportSaver(
      folders: saveFolders, settings: settings, names: names, messages: messages)
    self.clipboard = clipboard
    let outgoingFiles = OutgoingFiles(temporaryFiles)
    self.outgoingFiles = outgoingFiles
    self.copier = ExportCopier(
      clipboard: clipboard, files: outgoingFiles, names: names, settings: settings,
      messages: messages)
    self.editors = OpenEditors(
      windows: editorWindows, copier: copier, saver: saver, messages: messages,
      settings: settings)
    self.pinBoard = PinBoard(presenter: pins, messages: messages)
    self.tallestScrollingCapture = tallestScrollingCapture
    settings.whenChanged = { [weak self] in self?.applySettings() }
  }

  /// Gets Cropt ready. Call it once, when the application opens.
  ///
  /// Starts listening for the global shortcuts and deletes the temporary files that a forced quit
  /// left behind. With the menu bar icon hidden, it also opens the settings, because nothing else
  /// would show that Cropt is open. After a start `atLogin`, nobody is waiting for that.
  public func start(atLogin: Bool = false) async {
    menuBar.showsIcon = showsMenuBarIcon
    if !showsMenuBarIcon, !atLogin { settingsWindow.showSettings() }
    // First, so the shortcuts work while a message below waits for an answer.
    let refusedShortcuts = shortcuts.start()
    await deleteTemporaryFiles { try temporaryFiles.removeAll() }
    if let refusedShortcuts, await messages.present(refusedShortcuts) {
      settingsWindow.showSettings()
    }
  }

  /// Cleans up. Call it when the application is about to quit.
  public func stop() {
    // There is no time left to tell the user about a failure. `start` tries again next time.
    try? temporaryFiles.removeAll()
  }

  /// The menu bar menu, from top to bottom.
  public var menuItems: [AppMenuItem] {
    CaptureStart.allCases.map { start in
      AppMenuItem(
        title: start.title, shortcut: shortcuts.menuShortcut(for: start), command: start.command)
    } + editors.menuItems + [
      AppMenuItem(
        title: "Settings…", shortcut: Shortcut(key: ",", modifiers: [.command]),
        command: .openSettings),
      AppMenuItem(
        title: "Quit Cropt", shortcut: Shortcut(key: "q", modifiers: [.command]), command: .quit),
    ]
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
    case .showEditor(let id):
      editors.bringToFront(id)
    case .openSettings:
      settingsWindow.showSettings()
    case .openAgain:
      editors.bringAllToFront()
      // Last, so the small settings window ends in front. With the menu bar icon hidden, there is no
      // other way to it.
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
      screen: screen, controls: scrollingControls, tallestImage: tallestScrollingCapture)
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
    if let new { await run(actions, on: new) }
  }

  /// The part of `capture` that only one Capture at a time can be in. Returns `nil` when there is no
  /// Capture. The user was told why, unless the user cancelled.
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
        thumbnail = try await makeThumbnail(of: capture)
      }
      if settings[.playsSounds] { sounds.playCaptureSound() }
      thumbnail.export.info.name = await names.askForName(of: thumbnail.export.info)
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

  private func selectionAids(frozenImages: [Display.ID: CGImage]?) -> SelectionAids {
    SelectionAids(settings: settings, screen: screen, frozenImages: frozenImages)
  }

  // MARK: Settings

  /// Makes what is on screen follow the settings.
  private func applySettings() {
    menuBar.showsIcon = showsMenuBarIcon
    if quickAccessLayout != settings.quickAccessLayout { showThumbnails() }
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

  /// Does what the user asked for with one Pin.
  public func perform(_ action: PinAction, on id: Pin.ID) {
    pinBoard.perform(action, on: id)
  }

  // MARK: Quick Access

  /// Does what the user asked for with one Thumbnail, and returns when it is done.
  public func perform(_ action: ThumbnailAction, on id: Thumbnail.ID) async {
    guard let thumbnail = thumbnailOnScreen(id) else { return }
    switch action {
    case .copy:
      _ = await copier.copy(from: .thumbnail(id), whenCopied: { self.markAsKept(id) }) {
        thumbnail.export
      }
      await deleteUnusedFiles()
    case .save:
      _ = await save(thumbnail)
    case .edit:
      // The stack is on the display where the user clicked.
      guard let quickAccessDisplay else { return }
      await edit(id, on: quickAccessDisplay)
    case .pin:
      // The stack is on the display where the user clicked.
      guard let quickAccessDisplay else { return }
      if await pinBoard.pin(
        thumbnail.export, sizeOnScreen: thumbnail.sizeOnScreen, on: quickAccessDisplay)
      {
        markAsKept(id)
      }
    case .close:
      // Closing now would lose the Capture if something fails. It closes after success.
      if runningSaves[id] != nil || runningActions[id] != nil {
        closeWhenSafe.insert(id)
      } else {
        await close(id)
      }
    }
  }

  /// Returns whether the file is written. The Thumbnail does not have to be in the stack.
  private func save(_ thumbnail: Thumbnail) async -> Bool {
    let id = thumbnail.id
    // Once at a time, or an impatient second click would write a second file.
    guard runningSaves[id] == nil else { return false }
    let save = Task {
      let isSaved = await saver.save(thumbnail.export)
      // Before the save counts as ended, because quitting may be waiting for it.
      if isSaved { markAsKept(id) }
      runningSaves[id] = nil
      return isSaved
    }
    runningSaves[id] = save
    let isSaved = await save.value
    let closes = closeWhenSafe.remove(id) != nil

    guard isSaved, let index = thumbnails.firstIndex(where: { $0.id == id }) else {
      return isSaved
    }
    if closes {
      await close(id)
    } else {
      thumbnails[index].isSaved = true
      showThumbnails()
    }
    return true
  }

  /// Remembers that quitting does not lose this Capture any more.
  private func markAsKept(_ id: Thumbnail.ID) {
    guard let index = thumbnails.firstIndex(where: { $0.id == id }) else { return }
    thumbnails[index].export.info.isKeptElsewhere = true
  }

  private func close(_ id: Thumbnail.ID) async {
    thumbnails.removeAll { $0.id == id }
    showThumbnails()
    await deleteUnusedFiles()
  }

  private func quit() async {
    if await mayQuit() { application.quit() }
  }

  /// Whether Cropt has to wait for `mayQuit` before it ends. When not, it can end at once.
  public var needsTimeToQuit: Bool {
    !isQuitting
      && (!runningActions.isEmpty || !runningSaves.isEmpty || editors.needsTimeToQuit
        || unkeptCaptures > 0)
  }

  /// How many Captures quitting would lose, besides those in an Editor with changes.
  private var unkeptCaptures: Int {
    editors.unkeptCaptures
      + thumbnails.count { !$0.export.info.isKeptElsewhere && !editors.isEditing($0.id) }
  }

  /// Waits for the running copies, saves and After-Capture Actions, so nothing is cut short. Then it
  /// asks about changes in the Editors that never left Cropt, and once about all Captures that are
  /// nowhere else. Returns whether Cropt may end now.
  ///
  /// When one fails, the user was told and Cropt stays open, because its image is nowhere else.
  public func mayQuit() async -> Bool {
    // Another one can start during the wait. Each task leaves its list before it ends.
    while let running = runningActions.values.first ?? runningSaves.values.first {
      guard await running.value else { return false }
    }
    await copier.finish()
    guard await editors.mayQuit() else { return false }
    let lost = unkeptCaptures
    if lost > 0, await !messages.present(.quittingLosesCaptures(lost)) { return false }
    isQuitting = true
    return true
  }

  /// Gets the image ready, because a drag has to start at once and a large image takes a moment.
  /// Call it when the user is likely to drag.
  public func prepareForDragging(_ id: Thumbnail.ID) async {
    let options = settings.exportOptions
    guard let export = thumbnailOnScreen(id)?.export, !export.isPrepared(for: options),
      preparingForDragging.insert(id).inserted
    else { return }
    defer { preparingForDragging.remove(id) }
    // The Thumbnail may be gone by then, or hold another image after its Editor closed.
    guard var ready = await export.prepared(for: options),
      let index = thumbnails.firstIndex(where: { $0.id == id && $0.export.id == export.id })
    else { return }
    // The user may have copied it in the meantime.
    ready.info = thumbnails[index].export.info
    thumbnails[index].export = ready
  }

  /// Writes the whole image to a temporary file that the user can drag into another app.
  ///
  /// The file exists until the Thumbnail closes, or longer if it was also copied. Returns `nil`,
  /// and tells the user, when it could not be written.
  public func fileForDragging(_ id: Thumbnail.ID) -> URL? {
    guard let thumbnail = thumbnailOnScreen(id) else { return nil }
    return fileForDragging(thumbnail.export, from: .thumbnail(id))
  }

  /// Remembers that another app took the file from `fileForDragging`.
  public func fileWasDropped(_ id: Thumbnail.ID) {
    markAsKept(id)
  }

  /// `export` is `nil` when it could not be made.
  private func fileForDragging(_ export: Export?, from owner: OutgoingFiles.Owner) -> URL? {
    do {
      guard let export else { throw CocoaError(.fileWriteUnknown) }
      return try outgoingFiles.file(
        with: export, options: settings.exportOptions, named: names.fileName(for: export.info),
        for: owner)
    } catch {
      // The drag cannot wait for the user to read a message.
      Task { _ = await messages.present(.dragFailed) }
      return nil
    }
  }

  /// Deletes the files nobody needs: the Thumbnail or Editor they came from closed, and they are not
  /// on the clipboard any more.
  private func deleteUnusedFiles() async {
    await deleteTemporaryFiles {
      try outgoingFiles.remove { owner, file in !isOpen(owner) && !clipboard.offers(file) }
    }
  }

  private func isOpen(_ owner: OutgoingFiles.Owner) -> Bool {
    switch owner {
    case .thumbnail(let id): thumbnails.contains { $0.id == id }
    case .editor(let id): editors.isOpen(id)
    }
  }

  private func deleteTemporaryFiles(_ delete: () throws -> Void) async {
    do {
      try delete()
    } catch {
      _ = await messages.present(.temporaryFileNotDeleted)
    }
  }

  /// Prepares a Thumbnail without showing it.
  private func makeThumbnail(of capture: Capture) async throws -> Thumbnail {
    async let preview = capture.preview(fitting: Thumbnail.previewLimit)
    let info = CaptureInfo(takenAt: clock.now, pixelsPerPoint: capture.pixelsPerPoint)
    guard let export = await Export(of: capture.image, info: info), let preview = await preview
    else {
      throw ScreenCaptureError.failed
    }
    let id = Thumbnail.ID(number: nextThumbnailNumber)
    nextThumbnailNumber += 1
    let sizeOnScreen = CGSize(
      width: CGFloat(capture.image.width) / capture.pixelsPerPoint,
      height: CGFloat(capture.image.height) / capture.pixelsPerPoint)
    return Thumbnail(id: id, preview: preview, sizeOnScreen: sizeOnScreen, export: export)
  }

  private func add(_ thumbnail: Thumbnail, on display: Display) {
    thumbnails.append(thumbnail)
    quickAccessDisplay = display
    showThumbnails()
  }

  // MARK: After-Capture Actions

  /// Does `actions`, and lets closing the Thumbnail and quitting wait for them.
  private func run(_ actions: Set<AfterCaptureAction>, on new: NewCapture) async {
    let id = new.thumbnail.id
    let running = Task {
      let allWorked = await perform(actions, on: new)
      runningActions[id] = nil
      return allWorked
    }
    runningActions[id] = running
    let allWorked = await running.value
    if closeWhenSafe.remove(id) != nil, allWorked { await close(id) }
    await deleteUnusedFiles()
  }

  /// Does `actions` one after another. Returns whether all of them worked. When one fails, the user is told and the next ones follow.
  ///
  /// When one fails or is cancelled, the Thumbnail appears even if the user did not choose it: the
  /// Capture may be nowhere else, and the user can try again from there.
  private func perform(_ actions: Set<AfterCaptureAction>, on new: NewCapture) async -> Bool {
    var thumbnail = new.thumbnail
    let id = thumbnail.id
    // As after a click on Edit: the Thumbnail waits until the Editor closes. From the start, so it
    // does not appear for a moment.
    if actions.contains(.openEditor) { beingEdited.insert(id) }
    if actions.contains(.showThumbnail) { add(thumbnail, on: new.display) }

    var allWorked = true
    if actions.contains(.copy) {
      let export = thumbnail.export
      let isCopied = await copier.copy(from: .thumbnail(id)) { export }
      allWorked = isCopied
      thumbnail.export.info.isKeptElsewhere = isCopied
    }
    if actions.contains(.pin) {
      let isPinned = await pinBoard.pin(
        thumbnail.export, sizeOnScreen: thumbnail.sizeOnScreen, on: new.display)
      allWorked = allWorked && isPinned
      if isPinned { thumbnail.export.info.isKeptElsewhere = true }
    }
    // After the quick ones, because a disk can be slow and the first save asks for a folder.
    if actions.contains(.save) {
      thumbnail.isSaved = await saveOnce(thumbnail)
      allWorked = allWorked && thumbnail.isSaved
      if thumbnail.isSaved { thumbnail.export.info.isKeptElsewhere = true }
    }
    if thumbnail.export.info.isKeptElsewhere { markAsKept(id) }
    if !allWorked, !actions.contains(.showThumbnail) { add(thumbnail, on: new.display) }
    // Last, so its window ends in front.
    if actions.contains(.openEditor) { await openEditor(for: thumbnail, on: new.display) }
    return allWorked
  }

  /// Saves, unless the user did that from the Thumbnail in the meantime.
  private func saveOnce(_ thumbnail: Thumbnail) async -> Bool {
    if let save = runningSaves[thumbnail.id] { return await save.value }
    if thumbnails.contains(where: { $0.id == thumbnail.id && $0.isSaved }) { return true }
    return await save(thumbnail)
  }

  /// Opens the Editor after a Capture, with or without a Thumbnail to return to.
  private func openEditor(for thumbnail: Thumbnail, on display: Display) async {
    if thumbnails.contains(where: { $0.id == thumbnail.id }) {
      return await edit(thumbnail.id, on: display)
    }
    let isOpen = await editors.open(thumbnail.export, from: nil, on: display)
    beingEdited.remove(thumbnail.id)
    if !isOpen { add(thumbnail, on: display) }
  }

  private func showThumbnails() {
    guard let quickAccessDisplay else { return }
    let layout = settings.quickAccessLayout
    quickAccessLayout = layout
    quickAccess.show(
      thumbnails.filter { !beingEdited.contains($0.id) }, on: quickAccessDisplay, layout: layout)
  }

  private func thumbnailOnScreen(_ id: Thumbnail.ID) -> Thumbnail? {
    beingEdited.contains(id) ? nil : thumbnails.first { $0.id == id }
  }

  // MARK: Editor

  /// Does what the user asked for with the image in `editor`, and returns when it is done.
  public func perform(_ action: EditorAction, in editor: Editor) async {
    guard editors.isOpen(editor) else { return }
    switch action {
    case .copy:
      await editors.copy(from: editor)
      await deleteUnusedFiles()
    case .save:
      await editors.save(from: editor)
    case .close:
      guard await editors.close(editor) else { return }
      bringThumbnailBack(from: editor)
      await deleteUnusedFiles()
    }
  }

  /// Gets the edited image ready, because a drag has to start at once and a large image takes a
  /// moment. Call it when the user is likely to drag.
  public func prepareForDragging(from editor: Editor) async {
    await editors.prepareForDragging(from: editor, with: settings.exportOptions)
  }

  /// Writes the edited image to a temporary file that the user can drag into another app.
  ///
  /// The file exists until the Editor closes, or longer if it was also copied. Returns `nil`, and tells the user, when it could not
  /// be written. Call `fileWasDropped` when another app took it.
  public func fileForDragging(from editor: Editor) -> URL? {
    guard editors.isOpen(editor) else { return nil }
    return fileForDragging(editors.exportForDragging(from: editor), from: .editor(editor.id))
  }

  /// Remembers that another app took the file from `fileForDragging`.
  public func fileWasDropped(from editor: Editor) {
    editors.fileWasDropped(from: editor)
  }

  /// Opens the Editor of a Thumbnail on `display`, wherever Quick Access is by then.
  private func edit(_ id: Thumbnail.ID, on display: Display) async {
    // At once, so a second click cannot open a second Editor.
    beingEdited.insert(id)
    showThumbnails()
    if let save = runningSaves[id] { _ = await save.value }
    // The user may have closed the Thumbnail during that save.
    if let thumbnail = thumbnails.first(where: { $0.id == id }),
      await editors.open(thumbnail.export, from: id, on: display)
    {
      return
    }
    beingEdited.remove(id)
    showThumbnails()
  }

  /// Shows the Thumbnail again after its Editor closed. When something was exported, it holds that
  /// image, so the unedited one cannot be shared by mistake. When the user undid every change, it
  /// holds the original.
  private func bringThumbnailBack(from editor: Editor) {
    guard let id = editor.thumbnail else { return }
    let index = thumbnails.firstIndex { $0.id == id }
    if let index, editor.isUnchanged {
      if editor.isSaved { thumbnails[index].isSaved = true }
    } else if let index, let last = editor.lastExport {
      let pointsPerPixel =
        thumbnails[index].sizeOnScreen.width / editor.renderer.imageBounds.width
      thumbnails[index].sizeOnScreen = CGSize(
        width: last.size.width * pointsPerPixel, height: last.size.height * pointsPerPixel)
      thumbnails[index].preview = last.preview
      thumbnails[index].export = last.export
      thumbnails[index].isSaved = editor.isLastExportSaved
    }
    if editor.isKeptElsewhere { markAsKept(id) }
    beingEdited.remove(id)
    showThumbnails()
  }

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
