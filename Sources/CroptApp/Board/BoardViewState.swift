import Observation

/// What the bars of the Board show about its window. None of it changes the Export.
@MainActor
@Observable
final class BoardViewState {
  /// Without the buttons that close, minimise and enlarge the window.
  var isFullScreen = false
}
