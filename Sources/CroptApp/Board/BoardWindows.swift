import AppKit
import CroptCore

/// Shows the Board in its only window. The window stays in memory when the user closes it.
@MainActor
final class BoardWindows: BoardPresenting {
  /// Called when the user asks for something. Set it before the Board opens.
  var perform: (BoardAction) -> Void = { _ in }

  /// How the finished image is dragged out. Set it before the Board opens.
  var dragOut = DragOutHandlers()

  private let application: NSApplication
  private var window: BoardWindow?

  init(application: NSApplication) {
    self.application = application
  }

  func show(_ board: Board) {
    let window =
      window
      ?? BoardWindow(board: board, screen: .main, dragOut: dragOut) { [weak self] in
        self?.perform($0)
      }
    self.window = window
    application.bringToFront(window)
  }

  func bringForwardIfOpen() {
    guard let window, window.isVisible, !window.isMiniaturized else { return }
    application.bringToFront(window)
  }
}
