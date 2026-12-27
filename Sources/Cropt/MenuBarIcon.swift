import AppKit
import CroptCore

/// The Cropt icon in the menu bar and the menu it opens.
@MainActor
final class MenuBarIcon: NSObject, NSMenuDelegate {
  private let items: () -> [AppMenuItem]
  private let perform: (AppCommand) -> Void
  private let statusItem: NSStatusItem

  /// Shows a menu with `items`, read again each time it opens, and calls `perform` with the command
  /// of the one the user chooses.
  init(items: @escaping () -> [AppMenuItem], perform: @escaping (AppCommand) -> Void) {
    self.items = items
    self.perform = perform
    self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    super.init()

    statusItem.button?.image = NSImage(systemSymbolName: "crop", accessibilityDescription: "Cropt")
    statusItem.menu = makeMenu()
  }

  private func makeMenu() -> NSMenu {
    let menu = NSMenu()
    // Menu bar menus follow the menu bar, not the app, so they need their own light setting.
    menu.appearance = NSAppearance(named: .aqua)
    menu.delegate = self
    return menu
  }

  /// macOS calls this before the menu opens. The user may have changed a shortcut or the keyboard
  /// layout since the last time.
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.items = items().map(makeMenuItem)
  }

  private func makeMenuItem(_ item: AppMenuItem) -> NSMenuItem {
    let menuItem = NSMenuItem(
      title: item.title, action: #selector(menuItemChosen), keyEquivalent: item.shortcut?.key ?? "")
    // CroptCore already gives the key of the user's layout, so macOS must not translate it again.
    menuItem.allowsAutomaticKeyEquivalentLocalization = false
    if let shortcut = item.shortcut {
      menuItem.keyEquivalentModifierMask = modifierFlags(for: shortcut)
    }
    menuItem.target = self
    menuItem.representedObject = item.command
    return menuItem
  }

  private func modifierFlags(for shortcut: Shortcut) -> NSEvent.ModifierFlags {
    var flags: NSEvent.ModifierFlags = []
    for modifier in shortcut.modifiers {
      switch modifier {
      case .command: flags.insert(.command)
      case .control: flags.insert(.control)
      case .option: flags.insert(.option)
      case .shift: flags.insert(.shift)
      }
    }
    return flags
  }

  @objc private func menuItemChosen(_ sender: NSMenuItem) {
    guard let command = sender.representedObject as? AppCommand else {
      // Stops debug builds only: `makeMenuItem` gives every item a command.
      assertionFailure("Menu item without a command")
      return
    }
    perform(command)
  }
}
