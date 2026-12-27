import AppKit
import CroptCore

/// Covers every display, shows which window is under the pointer and waits for a click.
@MainActor
final class WindowSelectionOverlay: WindowSelecting {
  private let panels = SelectionPanels<WindowSelection>()
  private var views: [WindowSelectionView] = []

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
    guard let pointer = CGEvent(source: nil)?.location else { return }
    highlightWindow(at: pointer)
  }

  private func highlightWindow(at point: CGPoint) {
    let selection = WindowList.makePicker().selection(at: point)
    for view in views { view.highlighted = selection?.window.frame }
  }

  /// Chooses the window under a click. A click where there is none does nothing, so the user can
  /// try again.
  private func choose(at point: CGPoint) {
    guard let selection = WindowList.makePicker().selection(at: point) else { return }
    panels.finish(selection)
  }
}
