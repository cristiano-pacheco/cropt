import AppKit
import CroptCore

/// Shows the Board in its only window. Only the Board stays in memory when the user closes it, and
/// a new window shows it again in the same place.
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
  /// Where the user left the window.
  private var place: CGRect?

  init(application: NSApplication) {
    self.application = application
  }

  var isOpen: Bool { window.map { $0.isVisible || $0.isMiniaturized } ?? false }

  func show(_ board: Board) {
    let window = window ?? makeWindow(for: board)
    self.window = window
    application.bringToFront(window)
  }

  private func makeWindow(for board: Board) -> BoardWindow {
    // The display may have been unplugged since.
    let place = place.flatMap { place in
      NSScreen.screens.contains { $0.visibleFrame.intersects(place) } ? place : nil
    }
    return BoardWindow(
      board: board, screen: .main, at: place,
      drops: [
        .captures { [weak self] in self?.dropCapture($0) },
        .images { [weak self] in self?.drop($0) },
      ],
      dragOut: dragOut,
      perform: { [weak self] in self?.perform($0) },
      closed: { [weak self] in self?.windowClosed() })
  }

  private func windowClosed() {
    guard let closing = window else { return }
    if !closing.styleMask.contains(.fullScreen) { place = closing.frame }
    window = nil
    // macOS still works with the window until it has closed.
    Task { withExtendedLifetime(closing) {} }
  }

  func bringForwardIfOpen() {
    guard let window, window.isVisible, !window.isMiniaturized else { return }
    application.bringToFront(window)
  }
}
