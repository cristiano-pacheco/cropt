import CroptCore

/// Stands in for the Editor's windows: remembers which are open, the one in front last.
@MainActor
final class InMemoryEditorWindows: EditorPresenting {
  private(set) var open: [Editor] = []
  /// The display each Editor opened on.
  private(set) var displays: [Editor.ID: Display.ID] = [:]

  func show(_ editor: Editor, on display: Display) {
    open.append(editor)
    displays[editor.id] = display.id
  }

  func bringToFront(_ editor: Editor) {
    guard open.contains(where: { $0.id == editor.id }) else { return }
    open.removeAll { $0.id == editor.id }
    open.append(editor)
  }

  func close(_ editor: Editor) {
    open.removeAll { $0.id == editor.id }
  }
}
