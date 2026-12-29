import AppKit

/// Makes the menu that gives windows their usual keys, such as ⌘V to paste and ⌘W to close.
///
/// A menu bar app never shows this menu, but without it macOS ignores those keys.
@MainActor
func makeMainMenu() -> NSMenu {
  let file = NSMenu(title: "File")
  file.addItem(
    withTitle: "Add Images…", action: #selector(BoardWindow.addImages), keyEquivalent: "o")
  file.addItem(withTitle: "Save", action: #selector(EditorWindow.saveDocument), keyEquivalent: "s")

  file.addItem(withTitle: "Done", action: #selector(EditorWindow.finish), keyEquivalent: "\r")

  let edit = NSMenu(title: "Edit")
  edit.addItem(withTitle: "Undo", action: #selector(EditorWindow.undo), keyEquivalent: "z")
  edit.addItem(withTitle: "Redo", action: #selector(EditorWindow.redo), keyEquivalent: "Z")
  edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
  edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
  edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
  edit.addItem(
    withTitle: "Duplicate", action: #selector(EditorWindow.duplicate), keyEquivalent: "d")
  edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")

  let view = NSMenu(title: "View")
  view.addItem(withTitle: "Zoom In", action: #selector(EditorWindow.zoomIn), keyEquivalent: "+")
  // The same key without Shift, on keyboards where + needs it.
  view.addItem(withTitle: "Zoom In", action: #selector(EditorWindow.zoomIn), keyEquivalent: "=")
  view.addItem(withTitle: "Zoom Out", action: #selector(EditorWindow.zoomOut), keyEquivalent: "-")
  view.addItem(
    withTitle: "Actual Size", action: #selector(EditorWindow.zoomToActualSize), keyEquivalent: "0")
  view.addItem(
    withTitle: "Fit in Window", action: #selector(EditorWindow.zoomToFit), keyEquivalent: "9")

  let window = NSMenu(title: "Window")
  window.addItem(
    withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")

  let main = NSMenu()
  for submenu in [file, edit, view, window] {
    let item = NSMenuItem()
    item.submenu = submenu
    main.addItem(item)
  }
  return main
}
