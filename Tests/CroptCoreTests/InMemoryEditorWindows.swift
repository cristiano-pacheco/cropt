import CroptCore

/// Stands in for the Editor's windows: remembers which are open, the one in front last.
@MainActor
final class InMemoryEditorWindows: EditorPresenting {
  private(set) var open: [Editor] = []

  func show(_ editor: Editor) {
    open.removeAll { $0.id == editor.id }
    open.append(editor)
  }

  func close(_ editor: Editor) {
    open.removeAll { $0.id == editor.id }
  }
}
