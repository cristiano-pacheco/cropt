import AppKit
import CroptCore

/// How an Editor's window reports what the user does with the image.
@MainActor
struct EditorHandlers {
  /// Called when the user copies, saves or closes.
  let perform: (EditorAction, Editor) -> Void
  /// Called when the user is likely to drag the image out.
  let prepareForDragging: (Editor) -> Void
  /// Gives the file to drag into another app, or `nil` when there is none.
  let fileForDragging: (Editor) -> URL?
  /// Called when another app took that file.
  let fileWasDropped: (Editor) -> Void
}

/// Shows each Editor in its own window.
@MainActor
final class EditorWindows: EditorPresenting {
  /// What the user can do with an Editor. Set it before the first Capture.
  var handlers: EditorHandlers?

  private let application: NSApplication
  private var windows: [Editor.ID: EditorWindow] = [:]

  init(application: NSApplication) {
    self.application = application
  }

  func show(_ editor: Editor) {
    guard let handlers else {
      // Stops debug builds only: `AppDelegate` sets the handlers before anything can be captured.
      assertionFailure("The Editor has no handlers")
      return
    }
    let window = windows[editor.id] ?? EditorWindow(editor: editor, handlers: handlers)
    windows[editor.id] = window
    // A menu bar app is never in front by itself.
    application.activate()
    window.makeKeyAndOrderFront(nil)
  }

  func close(_ editor: Editor) {
    windows.removeValue(forKey: editor.id)?.close()
  }
}
