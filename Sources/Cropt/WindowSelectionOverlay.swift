import AppKit
import CroptCore

/// Covers every display, shows which window is under the pointer and waits for a click.
@MainActor
final class WindowSelectionOverlay: WindowSelecting {
  private var panels: [SelectionPanel] = []
  private var views: [WindowSelectionView] = []
  private var continuation: CheckedContinuation<WindowSelection?, Never>?
  /// Keeps the highlight right while windows open, move and close under a still pointer.
  private var refreshing: Task<Void, Never>?

  init() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  func selectWindow() async -> WindowSelection? {
    finish(nil)
    return await withCheckedContinuation { continuation in
      self.continuation = continuation
      open()
    }
  }

  private func open() {
    for screen in NSScreen.screens {
      guard let display = PlacedDisplay(screen) else { continue }
      let panel = SelectionPanel(covering: screen)
      panel.keyboardLost = { [weak self] in
        // Wait for macOS to finish moving the keyboard, perhaps to the panel of another display.
        Task { self?.keepKeyboard() }
      }
      let view = WindowSelectionView(
        display: display,
        moved: { [weak self] in self?.highlightWindow(at: $0) },
        clicked: { [weak self] in self?.choose(at: $0) },
        cancelled: { [weak self] in self?.finish(nil) })
      panel.contentView = view
      panel.makeFirstResponder(view)
      panel.orderFrontRegardless()
      panels.append(panel)
      views.append(view)
    }
    guard !panels.isEmpty else { return finish(nil) }

    keepKeyboard()
    NSCursor.pointingHand.set()
    refreshing = Task { [weak self] in
      while !Task.isCancelled {
        self?.highlightWindowUnderPointer()
        try? await Task.sleep(for: .milliseconds(150))
      }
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
    finish(selection)
  }

  /// Makes sure one panel has the keyboard, so Escape always cancels, even after the user switches
  /// to another app during the selection.
  private func keepKeyboard() {
    guard !panels.contains(where: \.isKeyWindow) else { return }
    let pointer = NSEvent.mouseLocation
    let underPointer = panels.first { NSMouseInRect(pointer, $0.frame, false) }
    (underPointer ?? panels.first)?.makeKey()
  }

  private func finish(_ selection: WindowSelection?) {
    guard let continuation else { return }
    self.continuation = nil
    refreshing?.cancel()
    refreshing = nil
    let closing = panels
    panels = []
    views = []
    for panel in closing { panel.orderOut(nil) }
    NSCursor.arrow.set()
    continuation.resume(returning: selection)
  }

  @objc private func displaysChanged() {
    finish(nil)
  }
}
