import AppKit

/// Makes the menu that gives windows their usual keys, such as ⌘V to paste and ⌘W to close.
///
/// A menu bar app never shows this menu, but without it macOS ignores those keys.
@MainActor
func makeMainMenu() -> NSMenu {
  let edit = NSMenu(title: "Edit")
  edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
  edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
  edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
  edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
  edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
  edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")

  let window = NSMenu(title: "Window")
  window.addItem(
    withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")

  let main = NSMenu()
  for submenu in [edit, window] {
    let item = NSMenuItem()
    item.submenu = submenu
    main.addItem(item)
  }
  return main
}
