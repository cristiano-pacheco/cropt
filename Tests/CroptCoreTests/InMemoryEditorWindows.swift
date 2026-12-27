import CroptCore

/// Stands in for the Editor's windows: remembers which are open, the one in front last.
@MainActor
final class InMemoryEditorWindows: EditorPresenting {
  private(set) var open: [Editor] = []
  /// The display each Editor opened on.
  private(set) var displays: [Editor.ID: Display.ID] = [:]

  /// The Editors that no window of another app covers.
  private(set) var inFront: Set<Editor.ID> = []

  /// The user goes to another app, whose windows cover the Editors.
  func otherAppComesForward() {
    inFront = []
  }

  func show(_ editor: Editor, on display: Display) {
    inFront.insert(editor.id)
    open.append(editor)
    displays[editor.id] = display.id
  }

  func bringToFront(_ editor: Editor) {
    guard open.contains(where: { $0.id == editor.id }) else { return }
    open.removeAll { $0.id == editor.id }
    open.append(editor)
    inFront.insert(editor.id)
  }

  func bringAllToFront() {
    inFront = Set(open.map(\.id))
  }

  func close(_ editor: Editor) {
    open.removeAll { $0.id == editor.id }
    inFront.remove(editor.id)
  }
}
