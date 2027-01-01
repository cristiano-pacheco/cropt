import CoreGraphics
import Foundation

/// The Thumbnails, what the user does with them, and the After-Capture Actions, which start from
/// one.
@MainActor
final class QuickAccess {
  private let presenter: any QuickAccessPresenting
  private let settings: AppSettings
  private let copier: ExportCopier
  private let saver: ExportSaver
  private let pinBoard: PinBoard
  private let editors: OpenEditors
  private let messages: any MessagePresenting
  private let files: OutgoingFiles
  private let running: RunningWork
  private let kept: KeptImages
  private let boardIntake: BoardIntake

  private let clock: any Timekeeping

  /// The Captures the user closed. Their Thumbnails are still in `thumbnails`, so one that comes
  /// back gets its place again.
  private let recentlyClosed: RecentlyClosed

  /// Oldest first. Those that are not on screen are here too.
  private var thumbnails: [Thumbnail] = []
  /// The Captures that are only in a Pin: their Thumbnail never appeared, or is too long closed to
  /// come back. They stay in `thumbnails`, so the Pin can still open the Editor.
  private var onlyPinned: Set<Thumbnail.ID> = []
  /// Where the stack is: the display of the newest Capture.
  private var display: Display?
  /// How the stack was last shown.
  private var layout: QuickAccessLayout?
  private var nextNumber = 1
  /// The Thumbnails whose Editor is about to open.
  private var opening: Set<Thumbnail.ID> = []
  /// The Thumbnails that wait a moment for the picture of what their Editor shows.
  private var drawing: Set<Thumbnail.ID> = []
  /// Keep the pictures up to date while the Editor is open without the keyboard.
  private var following: [Thumbnail.ID: Task<Void, Never>] = [:]
  /// The Thumbnails whose image is being made ready for a drag.
  private var preparing: Set<Thumbnail.ID> = []
  /// The Thumbnails that close once all that is running for them worked and no drag goes on.
  private var closeWhenSafe: [Thumbnail.ID: Closing] = [:]
  /// How often the user went to the Editor of each Thumbnail. A copy or save that started before
  /// the last time closes nothing.
  private var timesEdited: [Thumbnail.ID: Int] = [:]
  /// The newest picture of each Thumbnail that was started, also while it is still being drawn.
  private var newestPicture: [Thumbnail.ID: Int] = [:]
  /// The Thumbnails whose image is being dragged. Closing one would delete the file before the
  /// other app has it.
  private var dragging: Set<Thumbnail.ID> = []
  /// The image of the last drag from each Thumbnail.
  private var dragged: [Thumbnail.ID: Export.ID] = [:]
  /// Take away what a button says after a copy or save.
  private var confirmations: [Thumbnail.ID: Task<Void, Never>] = [:]
  /// The same for Pins.
  private var pinConfirmations: [Pin.ID: Task<Void, Never>] = [:]
  /// The Pins the user closed while they were the only place of a Capture that was being saved or
  /// copied. They close once that worked.
  private var pinsToClose: Set<Pin.ID> = []

  private struct Closing {
    let reason: Receipt.Reason
    /// The image that is out. When the user changed it since, the Thumbnail stays. `nil` when the
    /// user closed the Thumbnail, whatever its image is.
    var image: Export.ID?
  }

  /// How long a Thumbnail waits for its picture before it appears with an empty card.
  private static let longestWaitForPicture = Duration.milliseconds(100)
  /// How long a button says that it worked.
  private static let confirmationTime = Duration.milliseconds(1500)

  init(
    presenter: any QuickAccessPresenting, settings: AppSettings, copier: ExportCopier,
    saver: ExportSaver, pinBoard: PinBoard, editors: OpenEditors, messages: any MessagePresenting,
    files: OutgoingFiles,
    running: RunningWork, kept: KeptImages, boardIntake: BoardIntake, clock: any Timekeeping
  ) {
    self.presenter = presenter
    self.settings = settings
    self.copier = copier
    self.saver = saver
    self.pinBoard = pinBoard
    self.editors = editors
    self.messages = messages
    self.files = files
    self.running = running
    self.kept = kept
    self.boardIntake = boardIntake
    self.clock = clock
    recentlyClosed = RecentlyClosed(clock: clock)
    recentlyClosed.receiptLeft = { [weak self] in self?.show() }
    recentlyClosed.gone = { [weak self] in self?.discard($0) }
  }

  // MARK: The stack

  /// Prepares a Thumbnail without showing it.
  func makeThumbnail(of capture: Capture, takenAt time: Date) async throws -> Thumbnail {
    async let preview = capture.preview(fitting: Thumbnail.previewLimit)
    let info = CaptureInfo(takenAt: time, pixelsPerPoint: capture.pixelsPerPoint)
    guard let export = await Export(of: capture.image, info: info), let preview = await preview
    else {
      throw ScreenCaptureError.failed
    }
    let id = Thumbnail.ID(number: nextNumber)
    nextNumber += 1
    let sizeOnScreen = CGSize(
      width: CGFloat(capture.image.width) / capture.pixelsPerPoint,
      height: CGFloat(capture.image.height) / capture.pixelsPerPoint)
    return Thumbnail(id: id, preview: preview, sizeOnScreen: sizeOnScreen, original: export)
  }

  /// Moves the Thumbnails when the user changed their corner or size.
  func applySettings() {
    if layout != settings.quickAccessLayout { show() }
  }

  private func add(_ thumbnail: Thumbnail, on display: Display) {
    thumbnails.append(thumbnail)
    self.display = display
    show()
  }

  private func show() {
    guard let display else { return }
    let layout = settings.quickAccessLayout
    self.layout = layout
    let items = thumbnails.compactMap { thumbnail -> QuickAccessItem? in
      if let receipt = recentlyClosed.receipt(of: thumbnail.id) { return .receipt(receipt) }
      guard isOnScreen(thumbnail.id) else { return nil }
      var thumbnail = thumbnail
      thumbnail.isSaved = imageID(of: thumbnail).map(thumbnail.savedImages.contains) ?? false
      thumbnail.isEdited =
        editors.editor(of: thumbnail.id).map { !$0.isUnchanged } ?? (thumbnail.edited != nil)
      return .thumbnail(thumbnail)
    }
    presenter.show(items, on: display, layout: layout)
  }

  /// A Thumbnail that is not closed is hidden only while the user works in its Editor.
  func isOnScreen(_ id: Thumbnail.ID) -> Bool {
    thumbnail(id) != nil && !opening.contains(id) && !drawing.contains(id) && !editors.hasFocus(id)
  }

  /// The Thumbnail, unless it is closed or was never there.
  private func thumbnail(_ id: Thumbnail.ID) -> Thumbnail? {
    isClosed(id) ? nil : thumbnails.first { $0.id == id }
  }

  private func isClosed(_ id: Thumbnail.ID) -> Bool {
    recentlyClosed.contains(id) || onlyPinned.contains(id)
  }

  /// Changes one Thumbnail, also one that is recently closed.
  private func update(_ id: Thumbnail.ID, _ change: (inout Thumbnail) -> Void) {
    guard let index = thumbnails.firstIndex(where: { $0.id == id }) else { return }
    change(&thumbnails[index])
  }

  // MARK: The current image

  /// The image as edited so far. Every way out uses it, because an earlier one may show what the
  /// user hides now.
  private func currentImage(of thumbnail: Thumbnail) -> CurrentImage {
    editors.currentImage(of: thumbnail.id) ?? .ready(thumbnail.export)
  }

  /// Tells the current image from others, or `nil` when nobody started to export it.
  private func imageID(of thumbnail: Thumbnail) -> Export.ID? {
    guard let editor = editors.editor(of: thumbnail.id) else { return thumbnail.export.id }
    return editor.imageID
  }

  private func hasSaved(_ image: Export.ID, of id: Thumbnail.ID) -> Bool {
    thumbnails.first { $0.id == id }?.savedImages.contains(image) ?? false
  }

  /// How large the current image is on screen, in points.
  private func sizeOnScreen(of thumbnail: Thumbnail) -> CGSize {
    editors.editor(of: thumbnail.id)?.sizeOnScreen ?? thumbnail.sizeOnScreen
  }

  /// Keeps an Export that was made, so the next way out is quick.
  private func keep(_ export: Export, of id: Thumbnail.ID) {
    editors.keep(export, of: id)
    update(id) { $0.keep(export) }
  }

  /// The Captures in a Thumbnail that quitting would lose, also because of edits that never left
  /// Cropt. Those that are closed do not count here. A Pin of one counts in `PinBoard`.
  var unkeptCaptures: Set<CaptureInfo.ID> {
    Set(
      thumbnails.filter { !isClosed($0.id) }
        .filter { !(imageID(of: $0).map(kept.contains) ?? false) }
        .map(\.original.info.id))
  }

  // MARK: What the user does

  /// Does what the user asked for with one Thumbnail, and returns when it is done. After a copy or
  /// save, `invertsClosing` does the opposite of what the setting says.
  func perform(
    _ action: ThumbnailAction, on id: Thumbnail.ID, invertsClosing: Bool = false
  ) async {
    // The stack is on the display where the user clicked.
    guard thumbnail(id) != nil, isOnScreen(id), let display else { return }
    // The user has the pointer again, so the last drag is over, even if macOS did not say so.
    dragging.remove(id)
    switch action {
    case .copy:
      await copy(id, invertsClosing: invertsClosing)
    case .save:
      await save(id, invertsClosing: invertsClosing)
    case .edit:
      await edit(id, on: display)
    case .pin:
      _ = await pin(id, on: display)
    case .close:
      closeWhenSafe[id] = Closing(reason: .closed)
      await closeIfSafe(id)
    case .addToBoard:
      await addToBoard(id)
    case .saveAll:
      await saveAll()
    case .addAllToBoard:
      await addAllToBoard()
    case .closeAll:
      await closeAll()
    }
  }

  /// Saves one after another, because the first save may ask for a folder. A Capture that is saved
  /// already gets no second file. The first failure ends it, or the user would hear of a full disk
  /// once for each.
  ///
  /// One whose Editor the user opens in the meantime does not close.
  private func saveAll() async {
    let edits = timesEdited
    for id in thumbnails.map(\.id) where isOnScreen(id) {
      guard let image = thumbnail(id).map(currentImage) else { continue }
      let closes = settings[.closesAfterExport] && timesEdited[id] == edits[id]
      if hasSaved(image.id, of: id) {
        if closes { await finish(id, with: image.id, as: .saved, closes: true) }
        continue
      }
      await save(id, closes: closes)
      guard hasSaved(image.id, of: id) else { return }
    }
  }

  private func closeAll() async {
    let asked = thumbnails.map(\.id).filter(isOnScreen)
    if asked.count > RecentlyClosed.most {
      let question = AppMessage.closingLosesCaptures(asked.count, kept: RecentlyClosed.most)
      guard await messages.present(question) else { return }
    }
    // The user may have closed or opened some during the question.
    let all = asked.filter(isOnScreen)
    for id in all { closeWhenSafe[id] = Closing(reason: .closed) }
    // Together, so they get one Receipt.
    await close(all.filter { takeClosing(of: $0) != nil }, because: .closed)
  }

  /// Copies the current image, from the Thumbnail or its Editor.
  func copy(_ id: Thumbnail.ID, invertsClosing: Bool = false) async {
    guard let thumbnail = thumbnail(id) else { return }
    let image = currentImage(of: thumbnail)
    let closes = settings[.closesAfterExport] != invertsClosing
    let edits = timesEdited[id]
    if await copy(image, of: id) {
      await finish(id, with: image.id, as: .copied, closes: closes && timesEdited[id] == edits)
    }
    await deleteUnusedFiles()
  }

  /// Saves the current image, from the Thumbnail or its Editor.
  func save(_ id: Thumbnail.ID, invertsClosing: Bool = false) async {
    await save(id, closes: settings[.closesAfterExport] != invertsClosing)
  }

  private func save(_ id: Thumbnail.ID, closes: Bool) async {
    guard let thumbnail = thumbnail(id) else { return }
    let image = currentImage(of: thumbnail)
    let edits = timesEdited[id]
    if await saveOnce(image, of: id) {
      await finish(id, with: image.id, as: .saved, closes: closes && timesEdited[id] == edits)
    }
  }

  /// Another app took the file of the last drag.
  func fileWasDropped(_ id: Thumbnail.ID) async {
    dragging.remove(id)
    if let image = dragged.removeValue(forKey: id) {
      await finish(id, with: image, as: .dropped, closes: settings[.closesAfterExport])
    }
  }

  /// No other app took the file of the last drag.
  func dragWasCancelled(_ id: Thumbnail.ID) async {
    dragging.remove(id)
    dragged[id] = nil
    await closeIfSafe(id)
  }

  /// Closes the Thumbnail and its Editor after the user got `image` out, or lets the button say that
  /// it worked. What the user changed during a slow save is not out yet, so then both stay.
  private func finish(
    _ id: Thumbnail.ID, with image: Export.ID, as reason: Receipt.Reason, closes: Bool
  ) async {
    guard let thumbnail = thumbnail(id) else { return }
    if closes, imageID(of: thumbnail) == image, closeWhenSafe[id]?.reason != .closed {
      closeWhenSafe[id] = Closing(reason: reason, image: image)
    }
    await closeIfSafe(id)
    guard self.thumbnail(id) != nil else { return }
    switch reason {
    case .copied: confirm(.copy, on: id)
    case .saved: confirm(.save, on: id)
    // No button started it.
    case .dropped, .closed: break
    }
  }

  /// Closes the Thumbnail if it should close and nothing speaks against it any more.
  private func closeIfSafe(_ id: Thumbnail.ID) async {
    if let reason = takeClosing(of: id) { await close([id], because: reason) }
  }

  /// Why the Thumbnail has to close now, or `nil` when it stays, perhaps only for a while. Closing
  /// earlier would lose the Capture if something fails, or the file of a drag.
  private func takeClosing(of id: Thumbnail.ID) -> Receipt.Reason? {
    guard !running.isRunning(from: .thumbnail(id)), !dragging.contains(id),
      let closing = closeWhenSafe.removeValue(forKey: id), let thumbnail = thumbnail(id),
      closing.image == nil || closing.image == imageID(of: thumbnail)
    else { return nil }
    return closing.reason
  }

  private func confirm(_ action: ThumbnailAction, on id: Thumbnail.ID) {
    let editor = editors.editor(of: id)
    update(id) { $0.confirmed = action }
    editor?.confirmed = action == .save ? .save : .copy
    show()
    confirmations[id]?.cancel()
    confirmations[id] = Task {
      try? await clock.wait(for: Self.confirmationTime)
      guard !Task.isCancelled else { return }
      update(id) { $0.confirmed = nil }
      editor?.confirmed = nil
      show()
    }
  }

  /// Pins the current image, from the Thumbnail or its Editor. Returns whether it worked.
  func pin(_ id: Thumbnail.ID, on display: Display) async -> Bool {
    guard let thumbnail = thumbnail(id) else { return false }
    return await pin(
      currentImage(of: thumbnail), of: id, sizeOnScreen: sizeOnScreen(of: thumbnail), on: display)
  }

  // The three below return whether it worked. The Thumbnail does not have to be in the stack.

  private func copy(_ image: CurrentImage, of id: Thumbnail.ID) async -> Bool {
    await run(.copy, on: id) { [self] in
      let export = await image.export()
      guard await copier.copy(export, from: .thumbnail(id)), let export else { return false }
      keep(export, of: id)
      return true
    }
  }

  private func save(_ image: CurrentImage, of id: Thumbnail.ID) async -> Bool {
    await run(.save, on: id, image: image.id) { [self] in
      let export = await image.export()
      guard await saver.save(export, from: .thumbnail(id)), let export else { return false }
      keep(export, of: id)
      update(id) { $0.savedImages.insert(image.id) }
      editors.editor(of: id)?.didSave(image.id)
      show()
      return true
    }
  }

  /// Saves, or waits for the save of this version that runs already. Otherwise an impatient second
  /// click would write a second file.
  private func saveOnce(_ image: CurrentImage, of id: Thumbnail.ID) async -> Bool {
    if let save = runningSave(of: image, from: id) { return await save.value }
    return await save(image, of: id)
  }

  private func runningSave(of image: CurrentImage, from id: Thumbnail.ID) -> Task<Bool, Never>? {
    running.newest(.save, from: .thumbnail(id), image: image.id)
  }

  private func pin(
    _ image: CurrentImage, of id: Thumbnail.ID, sizeOnScreen: CGSize, on display: Display
  ) async -> Bool {
    let hasWorked = await run(.pin, on: id) { [self] in
      await pinBoard.pin(await image.export(), of: id, sizeOnScreen: sizeOnScreen, on: display)
    }
    await closeIfSafe(id)
    return hasWorked
  }

  /// Runs `work`. After a failure the Thumbnail stays, also if the user closed it in the meantime.
  /// Call `closeIfSafe` afterwards.
  private func run(
    _ kind: RunningWork.Kind, on id: Thumbnail.ID, image: Export.ID? = nil,
    _ work: @escaping @MainActor () async -> Bool
  ) async -> Bool {
    let hasWorked = await running.run(kind, from: .thumbnail(id), image: image, work)
    closeWaitingPins(of: id, hasWorked: hasWorked)
    if !hasWorked { closeWhenSafe[id] = nil }
    return hasWorked
  }

  // MARK: Pins

  /// Does what the user asked for with one Pin, and returns when it is done.
  func perform(_ action: PinAction, on id: Pin.ID) async {
    guard let pin = pinBoard.pin(id) else { return }
    // Exactly what the Pin shows, which can be older than what the Editor shows.
    let image = CurrentImage.ready(pin.export)
    switch action {
    case .copy:
      if await copy(image, of: pin.thumbnail) { confirm(.copy, on: id) }
      await closeIfSafe(pin.thumbnail)
      await deleteUnusedFiles()
    case .save:
      if await saveOnce(image, of: pin.thumbnail) { confirm(.save, on: id) }
      await closeIfSafe(pin.thumbnail)
    case .edit:
      pinsToClose.remove(id)
      recentlyClosed.remove(pin.thumbnail)
      onlyPinned.remove(pin.thumbnail)
      if display == nil { display = pin.display }
      await edit(pin.thumbnail, on: pin.display)
    case .setOpacity(let opacity):
      pinBoard.setOpacity(of: id, to: opacity)
    case .close:
      closePins([id])
    case .closeAll:
      let lost = capturesOnly(in: pinBoard.ids).count
      if lost > RecentlyClosed.most {
        let question = AppMessage.closingLosesCaptures(lost, kept: RecentlyClosed.most)
        guard await messages.present(question) else { return }
      }
      closePins(pinBoard.ids)
    }
  }

  /// Closes Pins. A Capture that is nowhere else then goes to Recently Closed, with a Receipt.
  private func closePins(_ all: [Pin.ID]) {
    // Closing those now would lose the Capture if something fails.
    let busy = capturesOnly(in: all).filter { running.isRunning(from: .thumbnail($0)) }
    let waiting = all.filter { pinBoard.pin($0).map { busy.contains($0.thumbnail) } ?? false }
    pinsToClose.formUnion(waiting)
    let ids = all.filter { !waiting.contains($0) }
    guard let first = ids.lazy.compactMap(pinBoard.pin).first else { return }

    let captures = capturesOnly(in: ids)
    if display == nil { display = first.display }
    for id in ids { pinConfirmations.removeValue(forKey: id)?.cancel() }
    pinBoard.close(Set(ids))
    for id in captures {
      onlyPinned.remove(id)
      recentlyClosed.remove(id)
    }
    recentlyClosed.add(captures, because: .closed)
    show()
  }

  private func closeWaitingPins(of id: Thumbnail.ID, hasWorked: Bool) {
    let waiting = pinsToClose.filter { pinBoard.pin($0)?.thumbnail == id }
    if hasWorked, running.isRunning(from: .thumbnail(id)) { return }
    pinsToClose.subtract(waiting)
    if hasWorked { closePins(Array(waiting)) }
  }

  /// The Captures that have no Thumbnail, and no Pin besides `ids`. Oldest first.
  private func capturesOnly(in ids: [Pin.ID]) -> [Thumbnail.ID] {
    let closing = Set(ids.compactMap { pinBoard.pin($0)?.thumbnail })
    let others = pinBoard.ids.filter { !ids.contains($0) }
    let staying = Set(others.compactMap { pinBoard.pin($0)?.thumbnail })
    return thumbnails.map(\.id).filter {
      closing.contains($0) && !staying.contains($0) && isClosed($0)
    }
  }

  private func confirm(_ action: PinAction, on id: Pin.ID) {
    pinBoard.confirm(action, on: id)
    pinConfirmations[id]?.cancel()
    pinConfirmations[id] = Task {
      try? await clock.wait(for: Self.confirmationTime)
      if !Task.isCancelled { pinBoard.confirm(nil, on: id) }
    }
  }

  // MARK: Recently Closed

  /// Takes Captures off the screen, with their Editors. The user can bring them back.
  private func close(_ all: [Thumbnail.ID], because reason: Receipt.Reason) async {
    let ids = all.filter { thumbnail($0) != nil }
    for id in ids {
      confirmations.removeValue(forKey: id)?.cancel()
      update(id) { $0.confirmed = nil }
    }
    recentlyClosed.add(ids, because: reason)
    // All windows at once, so none is there without its Thumbnail while the image of another is
    // made. After that the user can have opened one again.
    let closed = ids.compactMap(editors.editor).filter(closeWindow)
    show()
    let takingBack = closed.map { editor in Task { await takeBack(from: editor) } }
    for task in takingBack { await task.value }
    await deleteUnusedFiles()
  }

  /// Brings a closed Capture back to its place, with its edits.
  func bringBack(_ id: Thumbnail.ID) {
    recentlyClosed.remove(id)
    show()
  }

  /// Stops the time of a Receipt while the pointer is over it.
  func holdReceipt(_ id: Thumbnail.ID, isHeld: Bool) {
    recentlyClosed.hold(id, isHeld: isHeld)
  }

  func clearRecentlyClosed() {
    recentlyClosed.discardAll()
    show()
  }

  /// Forgets a Capture for good, unless a Pin still shows it.
  private func discard(_ id: Thumbnail.ID) {
    guard !pinBoard.hasPin(of: id) else {
      onlyPinned.insert(id)
      return
    }
    if let editor = editors.editor(of: id) {
      following.removeValue(forKey: id)?.cancel()
      if editors.hasWindow(editor) { editors.closeWindow(of: editor) }
      editors.forget(editor)
    }
    thumbnails.removeAll { $0.id == id }
    dragged[id] = nil
    timesEdited[id] = nil
    newestPicture[id] = nil
  }

  /// The menu of the closed Captures, newest first, or nothing without any.
  var menuItems: [AppMenuItem] {
    let captures = recentlyClosed.ids.compactMap { id in thumbnails.first { $0.id == id } }
    guard !captures.isEmpty else { return [] }
    let items = captures.map { thumbnail in
      AppMenuItem(
        title: title(of: thumbnail), picture: thumbnail.preview, command: .bringBack(thumbnail.id))
    }
    return [
      AppMenuItem(
        title: "Recently Closed", symbol: "clock.arrow.circlepath",
        submenu: items + [
          AppMenuItem(title: "Clear Recently Closed", command: .clearRecentlyClosed)
        ]
      )
    ]
  }

  /// When it was taken and how many pixels it has, such as "14:32 – 1900 × 1100".
  private func title(of thumbnail: Thumbnail) -> String {
    let info = thumbnail.original.info
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = clock.timeZone
    let time = calendar.dateComponents([.hour, .minute], from: info.takenAt)
    let clockTime = [time.hour ?? 0, time.minute ?? 0].map { ($0 < 10 ? "0" : "") + "\($0)" }
    return "\(clockTime.joined(separator: ":")) – \(thumbnail.pixelSize)"
  }

  /// Deletes the temporary files that nobody needs any more.
  func deleteUnusedFiles() async {
    await files.deleteUnused { source in
      switch source {
      case .thumbnail(let id): thumbnail(id) != nil
      // Unlike a Thumbnail it never closes, so its files go as soon as no drag needs them.
      case .board: files.isDraggingBoard
      }
    }
  }

  // MARK: The Board

  /// Whether there is a Capture for `addAllToBoard`.
  /// Whether there is no Capture at all, also none in Recently Closed.
  var isEmpty: Bool { thumbnails.isEmpty }

  var hasOpenCaptures: Bool { thumbnails.contains { !isClosed($0.id) } }

  /// Puts every open Capture on the Board, oldest first, also one the user is editing. The
  /// Thumbnails stay, and no Capture counts as kept: the Board is only in memory.
  func addAllToBoard() async {
    await boardIntake.add(thumbnails.filter { !isClosed($0.id) }.map(currentImage))
  }

  /// The same for one Capture.
  func addToBoard(_ id: Thumbnail.ID) async {
    if let thumbnail = thumbnail(id) { await boardIntake.add([currentImage(of: thumbnail)]) }
  }

  // MARK: Dragging

  /// Makes the file for a drag, away from the main thread.
  func prepareForDragging(_ id: Thumbnail.ID) async {
    let options = settings.exportOptions
    guard let thumbnail = thumbnail(id), preparing.insert(id).inserted else { return }
    defer { preparing.remove(id) }
    guard let export = await currentImage(of: thumbnail).export(),
      !export.isPrepared(for: options), let ready = await export.prepared(for: options)
    else { return }
    keep(ready, of: id)
  }

  /// Gives the file for a drag. macOS cannot wait for it, so what was not prepared is made here and
  /// now.
  func fileForDragging(_ id: Thumbnail.ID) -> URL? {
    guard let thumbnail = thumbnail(id) else { return nil }
    // Whoever drags the image still needs it.
    closeWhenSafe[id] = nil
    let export = currentImage(of: thumbnail).exportNow()
    if let export { keep(export, of: id) }
    guard let file = files.fileForDragging(export, from: .thumbnail(id)) else { return nil }
    dragged[id] = export?.id
    dragging.insert(id)
    return file
  }

  // MARK: Editing

  /// Shows the Editor of a Thumbnail with the keyboard. It opens on `display`, wherever Quick
  /// Access is by then, unless it is open already.
  private func edit(_ id: Thumbnail.ID, on display: Display) async {
    staysForEditor(id)
    // At once, so a second click cannot open a second Editor.
    opening.insert(id)
    show()
    if let thumbnail = thumbnail(id), await editors.open(thumbnail, on: display) {
      startEditing(id)
    }
    opening.remove(id)
    show()
  }

  /// Goes to the Editor that the user chose from the menu.
  func showEditor(_ id: Editor.ID) async {
    guard let thumbnail = editors.thumbnail(of: id), let display else { return }
    await edit(thumbnail, on: display)
  }

  /// The user works in the Editor now. The old picture is not shown again: the user may be about to
  /// hide something in it.
  private func startEditing(_ id: Thumbnail.ID) {
    following.removeValue(forKey: id)?.cancel()
    drawing.remove(id)
    staysForEditor(id)
    update(id) { $0.preview = nil }
  }

  /// Cancels every closing that the user asked for before going to the Editor, also that of a copy
  /// or save that still runs. Without its Thumbnail, the Editor could not give its image to anyone.
  private func staysForEditor(_ id: Thumbnail.ID) {
    closeWhenSafe[id] = nil
    timesEdited[id, default: 0] += 1
  }

  /// Hides the Thumbnail when its Editor gets the keyboard, and brings it back with what the Editor
  /// shows when the keyboard goes elsewhere. Returns when it is there.
  func setFocus(of editor: Editor, to hasFocus: Bool) async {
    let id = editor.thumbnail
    guard editors.hasWindow(editor), editors.hasFocus(id) != hasFocus else { return }
    editors.setFocus(of: editor, to: hasFocus)
    if hasFocus {
      startEditing(id)
      show()
    } else {
      await showPicture(of: editor)
      if editors.hasWindow(editor), !editors.hasFocus(id) { follow(editor) }
    }
  }

  /// Shows the Thumbnail with a picture of what `editor` shows. When the picture takes long, an
  /// empty card comes first.
  private func showPicture(of editor: Editor) async {
    let id = editor.thumbnail
    drawing.insert(id)
    let wait = Task {
      try await clock.wait(for: Self.longestWaitForPicture)
      stopWaiting(for: id)
    }
    await drawPicture(of: editor)
    wait.cancel()
    stopWaiting(for: id)
    show()
  }

  private func stopWaiting(for id: Thumbnail.ID) {
    if drawing.remove(id) != nil { show() }
  }

  private func drawPicture(of editor: Editor) async {
    let id = editor.thumbnail
    let number = (newestPicture[id] ?? 0) + 1
    newestPicture[id] = number
    let size = editor.sizeOnScreen
    let content = editor.content
    let preview = await editor.renderer.preview(
      of: content, showing: ThumbnailPicture(of: size).pixels(in: content.crop),
      fitting: Thumbnail.previewLimit)
    // Not when the user went back to the Editor in the meantime. And an older picture may take longer
    // than a newer one, and show what the user has hidden since.
    guard !editors.hasFocus(id), newestPicture[id] == number else { return }
    update(id) {
      $0.preview = preview
      $0.sizeOnScreen = size
    }
  }

  /// Keeps the picture up to date while the Editor is open. A drag can go on after the keyboard
  /// went to another app.
  private func follow(_ editor: Editor) {
    let id = editor.thumbnail
    following[id]?.cancel()
    var last = editor.content
    let changes = Observations { editor.content }
    following[id] = Task {
      for await content in changes where content != last {
        guard !Task.isCancelled else { return }
        last = content
        await drawPicture(of: editor)
        show()
      }
    }
  }

  /// Closes the window of `editor`. The Thumbnail comes back at once, and gets the edited image as
  /// soon as it is ready. Until then the Editor stays without a window, so nothing can give away
  /// the unedited image.
  func close(_ editor: Editor) async {
    if closeWindow(of: editor) { await takeBack(from: editor) }
  }

  /// Returns whether there was a window.
  private func closeWindow(of editor: Editor) -> Bool {
    guard editors.hasWindow(editor) else { return false }
    following.removeValue(forKey: editor.thumbnail)?.cancel()
    editor.finishTyping()
    editors.closeWindow(of: editor)
    return true
  }

  /// Gives the edited image of an Editor without a window to its Thumbnail.
  private func takeBack(from editor: Editor) async {
    let id = editor.thumbnail
    guard !editors.hasWindow(editor) else { return }
    await showPicture(of: editor)

    guard let image = editors.currentImage(of: id), let export = await image.export(),
      // The user may have opened or closed it again, or closed the Thumbnail.
      editors.editor(of: id) === editor, !editors.hasWindow(editor), editor.imageID == export.id
    else { return }
    update(id) { thumbnail in
      thumbnail.edits = editor.edits
      thumbnail.edited = editor.isUnchanged ? nil : export
    }
    editors.forget(editor)
    show()
    await deleteUnusedFiles()
  }

  // MARK: After-Capture Actions

  /// Does `actions` with a new Capture. Closing the Thumbnail and quitting wait for them.
  func run(
    _ actions: Set<AfterCaptureAction>, on thumbnail: Thumbnail, display: Display
  ) async {
    _ = await run(.afterCapture, on: thumbnail.id) { [self] in
      await perform(actions, on: thumbnail, display: display)
    }
    await closeIfSafe(thumbnail.id)
    await deleteUnusedFiles()
  }

  /// Does `actions` one after another. Returns whether all of them worked. When one fails, the user
  /// is told and the next ones follow.
  ///
  /// When one fails or is cancelled, the Thumbnail appears even if the user did not choose it: the
  /// Capture may be nowhere else, and the user can try again from there.
  private func perform(
    _ actions: Set<AfterCaptureAction>, on new: Thumbnail, display: Display
  ) async -> Bool {
    var thumbnail = new
    let id = new.id
    // What the user edits in the meantime is not what these actions are for.
    let image = CurrentImage.ready(new.export)
    // As after a click on Edit: from the start, so the Thumbnail does not appear for a moment.
    if actions.contains(.openEditor) { opening.insert(id) }
    let hasThumbnail = !actions.isDisjoint(with: [.showThumbnail, .openEditor])
    if hasThumbnail {
      add(new, on: display)
    } else if actions.contains(.pin) {
      // The Pin has to find its Capture.
      onlyPinned.insert(id)
      thumbnails.append(new)
    }

    var results: [Bool] = []
    if actions.contains(.copy) { results.append(await copy(image, of: id)) }
    if actions.contains(.pin) {
      results.append(await pin(image, of: id, sizeOnScreen: new.sizeOnScreen, on: display))
    }
    // After the quick ones, because a disk can be slow and the first save asks for a folder.
    if actions.contains(.save) {
      let isSaved = await saveUnlessSaved(image, of: id)
      if isSaved { thumbnail.savedImages.insert(image.id) }
      results.append(isSaved)
    }
    let allWorked = !results.contains(false)
    if !allWorked, onlyPinned.remove(id) != nil {
      self.display = display
      show()
    } else if !allWorked, !thumbnails.contains(where: { $0.id == id }) {
      add(thumbnail, on: display)
    }
    // Last, so its window ends in front.
    if actions.contains(.openEditor) { await edit(id, on: display) }
    return allWorked
  }

  /// Saves, unless the user did that from the Thumbnail in the meantime.
  private func saveUnlessSaved(_ image: CurrentImage, of id: Thumbnail.ID) async -> Bool {
    if thumbnail(id)?.savedImages.contains(image.id) == true { return true }
    return await saveOnce(image, of: id)
  }
}
