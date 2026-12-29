import CoreGraphics
import Foundation

/// What the Board showed when the user asked for an Export.
struct BoardSnapshot: Sendable {
  let renderer: BoardRenderer
  let info: CaptureInfo
  let imageID: Export.ID

  /// Draws and encodes the image. Returns `nil` when it is too large for a file or for the memory.
  func export() -> Export? {
    renderer.flatImage().flatMap { Export(encoding: $0, info: info, id: imageID) }
  }

  /// The same, away from the main thread because large images take a while.
  @concurrent
  func exportInBackground() async -> Export? {
    export()
  }
}

/// Takes the Board out of Cropt as one Export. The Board always stays open.
@MainActor
final class BoardSharing {
  /// How long a button says that it worked.
  private static let confirmationTime = Duration.milliseconds(1500)

  private let board: Board
  private let copier: ExportCopier
  private let saver: ExportSaver
  private let files: OutgoingFiles
  private let settings: AppSettings
  private let messages: any MessagePresenting
  private let running: RunningWork
  private let kept: KeptImages
  private let clock: any Timekeeping
  /// The newest Export made for a drag. It may be of an earlier version.
  private var prepared: Export?
  private var isPreparing = false
  /// Takes away what a button says after a copy or save.
  private var confirmation: Task<Void, Never>?

  init(
    board: Board, copier: ExportCopier, saver: ExportSaver, files: OutgoingFiles,
    settings: AppSettings, messages: any MessagePresenting, running: RunningWork,
    kept: KeptImages, clock: any Timekeeping
  ) {
    self.board = board
    self.copier = copier
    self.saver = saver
    self.files = files
    self.settings = settings
    self.messages = messages
    self.running = running
    self.kept = kept
    self.clock = clock
  }

  /// Whether quitting would lose what is on the Board now.
  var wouldBeLost: Bool {
    !board.content.images.isEmpty && !(board.imageID.map(kept.contains) ?? false)
  }

  /// Copies what the Board shows now.
  func copy() async {
    board.applyCrop()
    await share(.copy, as: .copy) { [copier] in await copier.copy($0, from: .board) }
  }

  /// Saves what the Board shows now. A second click during a slow save writes no second file.
  func save() async {
    board.applyCrop()
    if let image = board.imageID, running.newest(.save, from: .board, image: image) != nil {
      return
    }
    await share(.save, as: .save) { [saver] in await saver.save($0, from: .board) }
  }

  private func share(
    _ action: BoardAction, as kind: RunningWork.Kind,
    with leave: @escaping @MainActor (Export) async -> Bool
  ) async {
    guard !board.content.images.isEmpty else { return }
    // As it is at the click, also when the user goes on meanwhile.
    let snapshot = board.makeSnapshot(at: clock.now)
    board.runningAction = action
    let hasWorked = await running.run(
      kind, from: .board, image: snapshot.imageID
    ) { [messages] in
      guard let export = await snapshot.exportInBackground() else {
        _ = await messages.present(.boardTooLarge)
        return false
      }
      return await leave(export)
    }
    if board.runningAction == action { board.runningAction = nil }
    if hasWorked { confirm(action) }
  }

  // MARK: Dragging

  /// Makes the image for a drag, away from the main thread.
  func prepareForDragging() async {
    let options = settings.exportOptions
    // The pointer only came near, which is no reason to end a crop.
    guard !board.content.images.isEmpty, !isPreparing, board.crop == nil else { return }
    let snapshot = board.makeSnapshot(at: clock.now)
    if let prepared, prepared.id == snapshot.imageID, prepared.isPrepared(for: options) { return }
    isPreparing = true
    defer { isPreparing = false }
    if let export = await snapshot.exportInBackground() {
      prepared = await export.prepared(for: options)
    }
  }

  /// Gives the file for a drag. macOS cannot wait for it, so what was not prepared is made here and
  /// now.
  func fileForDragging() -> URL? {
    board.applyCrop()
    guard !board.content.images.isEmpty else { return nil }
    let snapshot = board.makeSnapshot(at: clock.now)
    let ready = prepared.flatMap { $0.id == snapshot.imageID ? $0 : nil }
    guard var export = ready ?? snapshot.export() else {
      // The drag cannot wait for the user to read a message.
      Task { _ = await messages.present(.boardTooLarge) }
      return nil
    }
    export.info = snapshot.info
    return files.fileForDragging(export, from: .board)
  }

  private func confirm(_ action: BoardAction) {
    board.confirmed = action
    confirmation?.cancel()
    confirmation = Task {
      try? await clock.wait(for: Self.confirmationTime)
      if !Task.isCancelled { board.confirmed = nil }
    }
  }
}
