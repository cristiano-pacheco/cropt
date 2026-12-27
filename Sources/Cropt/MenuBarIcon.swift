import AppKit
import CroptCore

/// The Cropt icon in the menu bar and the menu it opens.
@MainActor
final class MenuBarIcon: NSObject {
  private let controller: AppController
  private let statusItem: NSStatusItem

  init(controller: AppController) {
    self.controller = controller
    self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    super.init()

    statusItem.button?.image = NSImage(systemSymbolName: "crop", accessibilityDescription: "Cropt")
    statusItem.menu = makeMenu()
  }

  private func makeMenu() -> NSMenu {
    let menu = NSMenu()
    // Menu bar menus follow the menu bar, not the app, so they need their own light setting.
    menu.appearance = NSAppearance(named: .aqua)
    for item in controller.menuItems {
      let menuItem = NSMenuItem(
        title: item.title, action: #selector(menuItemChosen), keyEquivalent: item.keyEquivalent)
      menuItem.target = self
      menuItem.representedObject = item.command
      menu.addItem(menuItem)
    }
    return menu
  }

  @objc private func menuItemChosen(_ sender: NSMenuItem) {
    guard let command = sender.representedObject as? AppCommand else {
      // Stops debug builds only: `makeMenu` gives every item a command.
      assertionFailure("Menu item without a command")
      return
    }
    controller.perform(command)
  }
}
