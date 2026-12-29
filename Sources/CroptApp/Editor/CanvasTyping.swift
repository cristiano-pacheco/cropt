import AppKit
import CroptCore

/// Puts the view for the keys over the text being written, on the canvas of an Editor or of the
/// Board, and undoes letter by letter there.
@MainActor
final class CanvasTyping {
  /// What the canvas does.
  struct Handlers {
    /// Shows what was written. It is called after every letter.
    var changed: () -> Void
    /// Leaves the typing, because the user pressed Escape.
    var escaped: () -> Void
    /// Says whether some of the typing was undone and can come back.
    var canRedoChanged: (Bool) -> Void
  }

  private let editing: ImageEditing
  private unowned let canvas: NSView
  /// What lies over the text on the canvas.
  private let overlay: NSView
  private let handlers: Handlers
  /// Takes the keys while the user writes.
  private(set) var view: EditorTextView?
  /// The style of the text being written, to notice when the bar changes it.
  private var style = AnnotationStyle()

  init(_ editing: ImageEditing, on canvas: NSView, below overlay: NSView, handlers: Handlers) {
    self.editing = editing
    self.canvas = canvas
    self.overlay = overlay
    self.handlers = handlers
  }

  /// Shows the view over `field`, the text being written, or removes it when there is none. `place`
  /// turns positions on the image into positions on the canvas.
  func show(_ field: TypingField?, at place: CGAffineTransform) {
    if let view, view.fieldID != field?.id { remove(view) }
    guard let field else { return }
    let view = view ?? add(for: field)
    followStyle(in: view)
    view.show(field, at: field.box.origin.applying(place), scale: place.a)
  }

  /// Puts a change of colour or size among the letters to undo, in the order they were made.
  private func followStyle(in view: EditorTextView) {
    let old = style
    guard editing.style != old else { return }
    style = editing.style
    view.breakUndoCoalescing()
    // Undoing comes back here, and that is what makes it possible to redo.
    view.undoManager?.registerUndo(withTarget: self) { typing in
      typing.editing.restyle { $0 = old }
      if let view = typing.view { typing.followStyle(in: view) }
      typing.handlers.changed()
    }
  }

  private func add(for field: TypingField) -> EditorTextView {
    let new = EditorTextView(
      field,
      handlers: EditorTextView.Handlers(
        textChanged: { [weak self] in
          self?.editing.write($0)
          self?.updateRedo()
          self?.handlers.changed()
        },
        escaped: { [weak self] in self?.handlers.escaped() }))
    style = editing.style
    view = new
    canvas.addSubview(new, positioned: .below, relativeTo: overlay)
    unsafe canvas.window?.makeFirstResponder(new)
    return new
  }

  private func remove(_ old: EditorTextView) {
    view = nil
    handlers.canRedoChanged(false)
    old.inputContext?.discardMarkedText()
    if unsafe canvas.window?.firstResponder === old {
      unsafe canvas.window?.makeFirstResponder(canvas)
    }
    old.removeFromSuperview()
  }

  /// Takes back the last letters or their style. Returns `false` when there are none.
  func undo() -> Bool {
    guard let manager = view?.undoManager, manager.canUndo else { return false }
    manager.undo()
    updateRedo()
    return true
  }

  /// Makes the last undone letters again. Returns `false` when there are none.
  func redo() -> Bool {
    guard let manager = view?.undoManager, manager.canRedo else { return false }
    manager.redo()
    updateRedo()
    return true
  }

  private func updateRedo() { handlers.canRedoChanged(view?.undoManager?.canRedo == true) }
}
