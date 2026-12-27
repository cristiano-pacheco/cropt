import AppKit
import CroptCore

/// The Cropt icon in the menu bar and the menu it opens.
@MainActor
final class MenuBarIcon: NSObject, MenuBarPresenting, NSMenuDelegate {
  /// Gives the lines of the menu, each time it opens. Set it before the icon shows.
  var items: () -> [AppMenuItem] = { [] }
  /// Called with the command of the line the user chooses.
  var perform: (AppCommand) -> Void = { _ in }

  private var statusItem: NSStatusItem?

  var showsIcon: Bool {
    get { statusItem != nil }
    set {
      guard newValue != showsIcon else { return }
      if let statusItem {
        NSStatusBar.system.removeStatusItem(statusItem)
        self.statusItem = nil
      } else {
        statusItem = makeStatusItem()
      }
    }
  }

  private func makeStatusItem() -> NSStatusItem {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "crop", accessibilityDescription: "Cropt")
    item.menu = makeMenu()
    return item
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
      menuItem.keyEquivalentModifierMask = shortcut.modifiers.appKitFlags
    }
    menuItem.target = self
    menuItem.representedObject = item.command
    return menuItem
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
