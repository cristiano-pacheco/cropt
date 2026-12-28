import AppKit
import CroptCore

/// How an Editor's window reports what the user does with the image.
@MainActor
struct EditorHandlers {
  /// Called when the user copies, saves or closes.
  let perform: (EditorAction, Editor) -> Void
  /// Called when the user starts or stops working in the window. See `EditorFocus`.
  let focusChanged: (Editor) -> Void
  /// Called when the user is likely to drag the image out.
  let prepareForDragging: (Editor) -> Void
  /// Gives the file to drag into another app, or `nil` when there is none.
  let fileForDragging: (Editor) -> URL?
  /// Called when that drag ends, with whether another app took the file.
  let dragEnded: (Editor, Bool) -> Void
}

/// Shows each Editor in its own window.
@MainActor
final class EditorWindows: EditorPresenting {
  /// What the user can do with an Editor. Set it before the first Capture.
  var handlers: EditorHandlers?

  private let application: NSApplication
  private var windows: [Editor.ID: EditorWindow] = [:]
  private let focus: EditorFocus

  init(application: NSApplication) {
    self.application = application
    focus = EditorFocus(application: application)
    focus.changed = { [weak self] window in self?.handlers?.focusChanged(window.editor) }
  }

  func show(_ editor: Editor, on display: Display) {
    guard let handlers else {
      // Stops debug builds only: `AppDelegate` sets the handlers before anything can be captured.
      assertionFailure("The Editor has no handlers")
      return
    }
    let window = EditorWindow(
      editor: editor, handlers: handlers, screen: NSScreen.showing(display))
    windows[editor.id] = window
    bringToFront(editor)
  }

  func bringToFront(_ editor: Editor) {
    guard let window = windows[editor.id] else { return }
    focus.expect(window)
    application.bringToFront(window)
  }

  func bringAllToFront() {
    // `orderedWindows` starts with the one in front, which has to come last.
    for window in application.orderedWindows.reversed()
    where window is EditorWindow && !window.isMiniaturized {
      application.bringToFront(window)
    }
  }

  /// Whether the user works in the window of `editor`. See `EditorFocus`.
  func hasFocus(_ editor: Editor) -> Bool {
    windows[editor.id].map(focus.contains) ?? false
  }

  func close(_ editor: Editor) {
    guard let window = windows.removeValue(forKey: editor.id) else { return }
    focus.forget(window)
    window.close()
  }
}
