import CoreGraphics
import CroptCore
import Observation

/// What the bars of the Board show about its window. None of it changes the Export.
@MainActor
@Observable
final class BoardViewState {
  /// Without the buttons that close, minimise and enlarge the window.
  var isFullScreen = false
  /// Whether the user holds something over the window that the Board takes.
  var isDropTarget = false
  /// Whether some of the typing was undone and can come back.
  var canRedoTyping = false
  /// What the bar says about the zoom. See `BoardViewport`.
  private(set) var zoom: CGFloat = 1
  private(set) var isFitted = true

  /// Whether `BoardCanvas.redo` would do something.
  func canRedo(on board: Board) -> Bool { canRedoTyping || board.canRedo }

  /// Only says what is new. To lay out a bar costs more than to move all images, and panning
  /// changes nothing in it.
  func show(_ viewport: BoardViewport) {
    if zoom != viewport.zoom { zoom = viewport.zoom }
    if isFitted != viewport.isFitted { isFitted = viewport.isFitted }
  }
}
