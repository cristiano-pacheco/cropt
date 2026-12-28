import AppKit
import CroptCore

/// Covers every display, shows which window is under the pointer and waits for a click.
@MainActor
final class WindowSelectionOverlay: WindowSelecting {
  private let panels = SelectionPanels<WindowSelection>()
  private var views: [WindowSelectionView] = []
  private let windows: () -> [ScreenWindow]
  private let pointer: () -> CGPoint?

  /// `windows` gives those on screen, from front to back. `pointer` is measured from the top left
  /// corner of the main display.
  init(windows: @escaping () -> [ScreenWindow], pointer: @escaping () -> CGPoint?) {
    self.windows = windows
    self.pointer = pointer
  }

  func selectWindow() async -> WindowSelection? {
    // Keeps the highlight right while windows open, move and close under a still pointer.
    let refreshing = Task { [weak self] in
      while !Task.isCancelled {
        self?.highlightWindowUnderPointer()
        try? await Task.sleep(for: .milliseconds(150))
      }
    }
    defer {
      refreshing.cancel()
      views = []
    }
    return await panels.choose(with: .pointingHand) { panel, screen in
      guard let display = PlacedDisplay(screen) else { return false }
      let view = WindowSelectionView(
        display: display,
        moved: { [weak self] in self?.highlightWindow(at: $0) },
        clicked: { [weak self] in self?.choose(at: $0) },
        cancelled: { [panels] in panels.finish(nil) })
      panel.show(view)
      views.append(view)
      return true
    }
  }

  private func highlightWindowUnderPointer() {
    if let pointer = pointer() { highlightWindow(at: pointer) }
  }

  private func highlightWindow(at point: CGPoint) {
    let selection = makePicker().selection(at: point)
    for view in views { view.highlighted = selection?.window.frame }
  }

  /// Chooses the window under a click. A click where there is none does nothing, so the user can
  /// try again.
  private func choose(at point: CGPoint) {
    guard let selection = makePicker().selection(at: point) else { return }
    panels.finish(selection)
  }

  private func makePicker() -> WindowPicker {
    WindowPicker(windows: windows(), displays: NSScreen.screens.compactMap(PlacedDisplay.init))
  }
}
