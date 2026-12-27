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
  private let files: OutgoingFiles
  private let running: RunningWork

  /// Oldest first. Those whose Capture is in an Editor are here too, but not on screen.
  private var thumbnails: [Thumbnail] = []
  /// Where the stack is: the display of the newest Capture.
  private var display: Display?
  /// How the stack was last shown.
  private var layout: QuickAccessLayout?
  private var nextNumber = 1
  /// The Thumbnails whose Capture is in an Editor. They are not on screen until it closes, because
  /// they would give away the unedited image.
  private var beingEdited: Set<Thumbnail.ID> = []
  /// The Thumbnails whose image is being made ready for a drag.
  private var preparing: Set<Thumbnail.ID> = []
  /// The Thumbnails the user closed while something was running. They close once all of it worked.
  private var closeWhenSafe: Set<Thumbnail.ID> = []

  init(
    presenter: any QuickAccessPresenting, settings: AppSettings, copier: ExportCopier,
    saver: ExportSaver, pinBoard: PinBoard, editors: OpenEditors, files: OutgoingFiles,
    running: RunningWork
  ) {
    self.presenter = presenter
    self.settings = settings
    self.copier = copier
    self.saver = saver
    self.pinBoard = pinBoard
    self.editors = editors
    self.files = files
    self.running = running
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
    return Thumbnail(id: id, preview: preview, sizeOnScreen: sizeOnScreen, export: export)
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
    presenter.show(
      thumbnails.filter { !beingEdited.contains($0.id) }, on: display, layout: layout)
  }

  private func thumbnailOnScreen(_ id: Thumbnail.ID) -> Thumbnail? {
    beingEdited.contains(id) ? nil : thumbnails.first { $0.id == id }
  }

  /// Changes one Thumbnail, unless it is closed.
  private func update(_ id: Thumbnail.ID, _ change: (inout Thumbnail) -> Void) {
    guard let index = thumbnails.firstIndex(where: { $0.id == id }) else { return }
    change(&thumbnails[index])
  }

  /// Remembers that quitting does not lose this Capture any more.
  private func markAsKept(_ id: Thumbnail.ID) {
    update(id) { $0.export.info.isKeptElsewhere = true }
    editors.markAsKept(from: id)
  }

  /// How many Captures quitting would lose, without counting those in an Editor.
  var unkeptCaptures: Int {
    thumbnails.count { !$0.export.info.isKeptElsewhere && !editors.isEditing($0.id) }
  }

  // MARK: What the user does

  /// Does what the user asked for with one Thumbnail, and returns when it is done.
  func perform(_ action: ThumbnailAction, on id: Thumbnail.ID) async {
    // The stack is on the display where the user clicked.
    guard let thumbnail = thumbnailOnScreen(id), let display else { return }
    switch action {
    case .copy:
      _ = await copy(thumbnail)
      await deleteUnusedFiles()
    case .save:
      // Once at a time, or an impatient second click would write a second file.
      guard running.newest(.saveFromThumbnail, from: .thumbnail(id)) == nil else { return }
      _ = await save(thumbnail)
    case .edit:
      await edit(id, on: display)
    case .pin:
      _ = await pin(thumbnail, on: display)
    case .close:
      // Closing now would lose the Capture if something fails.
      if running.isRunning(from: .thumbnail(id)) {
        closeWhenSafe.insert(id)
      } else {
        await close(id)
      }
    }
  }

  // The three below return whether it worked. The Thumbnail does not have to be in the stack.

  private func copy(_ thumbnail: Thumbnail) async -> Bool {
    await run(.copy, on: thumbnail.id) { [self] in
      guard await copier.copy(thumbnail.export, from: .thumbnail(thumbnail.id)) else {
        return false
      }
      markAsKept(thumbnail.id)
      return true
    }
  }

  private func save(_ thumbnail: Thumbnail) async -> Bool {
    await run(.saveFromThumbnail, on: thumbnail.id) { [self] in
      guard await saver.save(thumbnail.export) else { return false }
      markAsKept(thumbnail.id)
      update(thumbnail.id) { current in
        // It may hold an edited image by now, which is not saved.
        if current.export.id == thumbnail.export.id { current.isSaved = true }
      }
      show()
      return true
    }
  }

  private func pin(_ thumbnail: Thumbnail, on display: Display) async -> Bool {
    await run(.pin, on: thumbnail.id) { [self] in
      guard
        await pinBoard.pin(
          thumbnail.export, sizeOnScreen: thumbnail.sizeOnScreen, on: display)
      else { return false }
      markAsKept(thumbnail.id)
      return true
    }
  }

  /// Runs `work`, and then closes the Thumbnail if the user asked for that in the meantime. After a
  /// failure it stays.
  private func run(
    _ kind: RunningWork.Kind, on id: Thumbnail.ID, _ work: @escaping @MainActor () async -> Bool
  ) async -> Bool {
    let hasWorked = await running.run(kind, from: .thumbnail(id), work)
    if !hasWorked {
      closeWhenSafe.remove(id)
    } else if !running.isRunning(from: .thumbnail(id)), closeWhenSafe.remove(id) != nil {
      await close(id)
    }
    return hasWorked
  }

  private func close(_ id: Thumbnail.ID) async {
    thumbnails.removeAll { $0.id == id }
    show()
    await deleteUnusedFiles()
  }

  /// Deletes the temporary files that nobody needs any more.
  func deleteUnusedFiles() async {
    await files.deleteUnused { source in
      switch source {
      case .thumbnail(let id): thumbnails.contains { $0.id == id }
      case .editor(let id): editors.isOpen(id)
      }
    }
  }

  // MARK: Dragging

  func prepareForDragging(_ id: Thumbnail.ID) async {
    let options = settings.exportOptions
    guard let export = thumbnailOnScreen(id)?.export, !export.isPrepared(for: options),
      preparing.insert(id).inserted
    else { return }
    defer { preparing.remove(id) }
    guard let ready = await export.prepared(for: options) else { return }
    update(id) { thumbnail in
      // It may hold another image by now, after its Editor closed.
      guard thumbnail.export.id == ready.id else { return }
      let info = thumbnail.export.info
      thumbnail.export = ready
      // The user may have copied it in the meantime.
      thumbnail.export.info = info
    }
  }

  func fileForDragging(_ id: Thumbnail.ID) -> URL? {
    guard let thumbnail = thumbnailOnScreen(id) else { return nil }
    return files.fileForDragging(thumbnail.export, from: .thumbnail(id))
  }

  func fileWasDropped(_ id: Thumbnail.ID) {
    markAsKept(id)
  }

  // MARK: Editing

  /// Opens the Editor of a Thumbnail on `display`, wherever Quick Access is by then.
  private func edit(_ id: Thumbnail.ID, on display: Display) async {
    // At once, so a second click cannot open a second Editor.
    beingEdited.insert(id)
    show()
    _ = await running.newest(.saveFromThumbnail, from: .thumbnail(id))?.value
    // The user may have closed the Thumbnail during that save.
    if let thumbnail = thumbnails.first(where: { $0.id == id }),
      await editors.open(thumbnail.export, from: id, on: display)
    {
      // A copy may have ended while the Editor opened.
      if thumbnails.contains(where: { $0.id == id && $0.export.info.isKeptElsewhere }) {
        editors.markAsKept(from: id)
      }
      return
    }
    beingEdited.remove(id)
    show()
  }

  /// Shows the Thumbnail again after its Editor closed. When something was exported, it holds that
  /// image, so the unedited one cannot be shared by mistake. When the user undid every change, it
  /// holds the original.
  func bringThumbnailBack(from editor: Editor) {
    guard let id = editor.thumbnail else { return }
    update(id) { thumbnail in
      if editor.isUnchanged {
        if editor.isSaved { thumbnail.isSaved = true }
      } else if let last = editor.lastExport {
        let pointsPerPixel = thumbnail.sizeOnScreen.width / editor.renderer.imageBounds.width
        thumbnail.sizeOnScreen = CGSize(
          width: last.size.width * pointsPerPixel, height: last.size.height * pointsPerPixel)
        thumbnail.preview = last.preview
        thumbnail.export = last.export
        thumbnail.isSaved = editor.isLastExportSaved
      }
    }
    if editor.isKeptElsewhere { markAsKept(id) }
    beingEdited.remove(id)
    show()
  }

  // MARK: After-Capture Actions

  /// Does `actions` with a new Capture. Closing the Thumbnail and quitting wait for them.
  func run(
    _ actions: Set<AfterCaptureAction>, on thumbnail: Thumbnail, display: Display
  ) async {
    _ = await run(.afterCapture, on: thumbnail.id) { [self] in
      await perform(actions, on: thumbnail, display: display)
    }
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
    // As after a click on Edit: the Thumbnail waits until the Editor closes. From the start, so it
    // does not appear for a moment.
    if actions.contains(.openEditor) { beingEdited.insert(id) }
    if actions.contains(.showThumbnail) { add(new, on: display) }

    var results: [Bool] = []
    if actions.contains(.copy) { results.append(await copy(new)) }
    if actions.contains(.pin) { results.append(await pin(new, on: display)) }
    // After the quick ones, because a disk can be slow and the first save asks for a folder.
    if actions.contains(.save) {
      thumbnail.isSaved = await saveOnce(new)
      results.append(thumbnail.isSaved)
    }
    thumbnail.export.info.isKeptElsewhere = results.contains(true)
    let allWorked = !results.contains(false)
    if !allWorked, !actions.contains(.showThumbnail) { add(thumbnail, on: display) }
    // Last, so its window ends in front.
    if actions.contains(.openEditor) { await openEditor(for: thumbnail, on: display) }
    return allWorked
  }

  /// Saves, unless the user did that from the Thumbnail in the meantime.
  private func saveOnce(_ thumbnail: Thumbnail) async -> Bool {
    if let save = running.newest(.saveFromThumbnail, from: .thumbnail(thumbnail.id)) {
      return await save.value
    }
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
}
