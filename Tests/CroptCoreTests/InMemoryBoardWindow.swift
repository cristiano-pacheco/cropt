import CroptCore

/// Stands in for the window of the Board.
@MainActor
final class InMemoryBoardWindow: BoardPresenting {
  /// The Board the window shows, or `nil` when it is closed.
  private(set) var board: Board?
  /// Every Board that ever got a window.
  private(set) var shown: [Board] = []
  /// Whether no window of another app covers it.
  private(set) var isInFront = false

  var isOpen: Bool { board != nil }

  /// The user goes to another app, whose windows cover the Board.
  func otherAppComesForward() { isInFront = false }

  /// The user clicks the red button.
  func closeFromTitleBar() {
    board = nil
    isInFront = false
  }

  func show(_ board: Board) {
    if !shown.contains(where: { $0 === board }) { shown.append(board) }
    self.board = board
    isInFront = true
  }

  func bringForwardIfOpen() { isInFront = board != nil }
}
