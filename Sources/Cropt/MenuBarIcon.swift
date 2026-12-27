import AppKit
import CroptCore

/// The Cropt icon in the menu bar and the menu it opens.
@MainActor
final class MenuBarIcon: NSObject {
  private let perform: (AppCommand) -> Void
  private let statusItem: NSStatusItem

  /// Shows a menu with `items` and calls `perform` with the command of the one the user chooses.
  init(items: [AppMenuItem], perform: @escaping (AppCommand) -> Void) {
    self.perform = perform
    self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    super.init()

    statusItem.button?.image = NSImage(systemSymbolName: "crop", accessibilityDescription: "Cropt")
    statusItem.menu = makeMenu(items)
  }

  private func makeMenu(_ items: [AppMenuItem]) -> NSMenu {
    let menu = NSMenu()
    // Menu bar menus follow the menu bar, not the app, so they need their own light setting.
    menu.appearance = NSAppearance(named: .aqua)
    for item in items {
      let menuItem = NSMenuItem(
        title: item.title, action: #selector(menuItemChosen),
        keyEquivalent: item.shortcut?.key ?? "")
      if let shortcut = item.shortcut {
        menuItem.keyEquivalentModifierMask = modifierFlags(for: shortcut)
      }
      menuItem.target = self
      menuItem.representedObject = item.command
      menu.addItem(menuItem)
    }
    return menu
  }

  private func modifierFlags(for shortcut: Shortcut) -> NSEvent.ModifierFlags {
    var flags: NSEvent.ModifierFlags = []
    for modifier in shortcut.modifiers {
      switch modifier {
      case .command: flags.insert(.command)
      case .option: flags.insert(.option)
      case .shift: flags.insert(.shift)
      }
    }
    return flags
  }

  @objc private func menuItemChosen(_ sender: NSMenuItem) {
    guard let command = sender.representedObject as? AppCommand else {
      // Stops debug builds only: `makeMenu` gives every item a command.
      assertionFailure("Menu item without a command")
      return
    }
    perform(command)
  }
}
