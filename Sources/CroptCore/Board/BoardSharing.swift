import CoreGraphics
import Foundation

/// Takes the Board out of Cropt as one Export. The Board always stays open.
@MainActor
final class BoardSharing {
  /// How long a button says that it worked.
  private static let confirmationTime = Duration.milliseconds(1500)

  private let board: Board
  private let copier: ExportCopier
  private let saver: ExportSaver
  private let messages: any MessagePresenting
  private let running: RunningWork
  private let clock: any Timekeeping
  /// Takes away what a button says after a copy or save.
  private var confirmation: Task<Void, Never>?

  init(
    board: Board, copier: ExportCopier, saver: ExportSaver, messages: any MessagePresenting,
    running: RunningWork, clock: any Timekeeping
  ) {
    self.board = board
    self.copier = copier
    self.saver = saver
    self.messages = messages
    self.running = running
    self.clock = clock
  }

  /// Copies what the Board shows now.
  func copy() async {
    await share(.copy, as: .copy) { [copier] in await copier.copy($0, from: .board) }
  }

  /// Saves what the Board shows now. A second click during a slow save writes no second file.
  func save() async {
    guard running.newest(.save, from: .board, image: board.imageID) == nil else { return }
    await share(.save, as: .save) { [saver] in await saver.save($0, from: .board) }
  }

  private func share(
    _ action: BoardAction, as kind: RunningWork.Kind,
    with leave: @escaping @MainActor (Export) async -> Bool
  ) async {
    guard !board.content.images.isEmpty else { return }
    // As it is at the click, also when the user goes on meanwhile.
    let (image, renderer) = (board.imageID, BoardRenderer(scene: board.scene))
    let info = CaptureInfo(
      id: board.captureID, takenAt: clock.now, pixelsPerPoint: renderer.scene.pixelsPerPoint)
    board.runningAction = action
    let hasWorked = await running.run(kind, from: .board, image: image) { [messages] in
      guard let export = await renderer.export(info: info, id: image) else {
        _ = await messages.present(.boardTooLarge)
        return false
      }
      return await leave(export)
    }
    if board.runningAction == action { board.runningAction = nil }
    if hasWorked { confirm(action) }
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

extension BoardRenderer {
  /// Draws and encodes the image, away from the main thread. Returns `nil` when it is too large for
  /// a file or for the memory.
  @concurrent
  fileprivate func export(info: CaptureInfo, id: Export.ID) async -> Export? {
    flatImage().flatMap { Export(encoding: $0, info: info, id: id) }
  }
}
