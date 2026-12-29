import AppKit
import CroptCore

/// Shows the Board in its only window. The window stays in memory when the user closes it.
@MainActor
final class BoardWindows: BoardPresenting {
  /// Called when the user asks for something. Set it before the Board opens.
  var perform: (BoardAction) -> Void = { _ in }

  /// How the finished image is dragged out. Set it before the Board opens.
  var dragOut = DragOutHandlers()
  /// Called when the user drops images from outside Cropt. Set it before the Board opens.
  var drop: ([IncomingImage]) -> Void = { _ in }
  /// Called when the user drops a Thumbnail or the image of an Editor.
  var dropCapture: (Thumbnail.ID) -> Void = { _ in }

  private let application: NSApplication
  private var window: BoardWindow?

  init(application: NSApplication) {
    self.application = application
  }

  var isOpen: Bool { window.map { $0.isVisible || $0.isMiniaturized } ?? false }

  func show(_ board: Board) {
    let window =
      window
      ?? BoardWindow(
        board: board, screen: .main,
        drops: [
          .captures { [weak self] in self?.dropCapture($0) },
          .images { [weak self] in self?.drop($0) },
        ],
        dragOut: dragOut
      ) { [weak self] in self?.perform($0) }
    self.window = window
    application.bringToFront(window)
  }

  func bringForwardIfOpen() {
    guard let window, window.isVisible, !window.isMiniaturized else { return }
    application.bringToFront(window)
  }
}
