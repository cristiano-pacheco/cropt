import AppKit
import CroptCore

/// What Cropt needs from the menu bar.
@MainActor
protocol MenuBarPlacing: AnyObject {
  /// Puts the Cropt icon in the menu bar, where it opens `menu`.
  func add(_ menu: NSMenu)
  /// Takes the icon away.
  func remove()
}

/// The real menu bar.
@MainActor
final class SystemMenuBar: MenuBarPlacing {
  private var statusItem: NSStatusItem?

  func add(_ menu: NSMenu) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "crop", accessibilityDescription: "Cropt")
    item.menu = menu
    statusItem = item
  }

  func remove() {
    if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    statusItem = nil
  }
}

/// The Cropt icon in the menu bar and the menu it opens.
@MainActor
final class MenuBarIcon: NSObject, MenuBarPresenting, NSMenuDelegate {
  /// Gives the groups of the menu, each time it opens. Set it before the icon shows.
  var groups: () -> [[AppMenuItem]] = { [] }
  /// Called with the command of the line the user chooses.
  var perform: (AppCommand) -> Void = { _ in }

  private let menuBar: any MenuBarPlacing

  init(menuBar: any MenuBarPlacing) {
    self.menuBar = menuBar
  }

  var showsIcon = false {
    didSet {
      guard showsIcon != oldValue else { return }
      if showsIcon { menuBar.add(makeMenu()) } else { menuBar.remove() }
    }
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
    // A new separator for each place, because an item can be in a menu only once.
    menu.items = Array(groups().map { [.separator()] + $0.map(makeMenuItem) }.joined().dropFirst())
  }

  /// A picture that fits beside a title, with its own proportions.
  private static func picture(_ image: CGImage) -> NSImage {
    let scale = min(1, 40 / CGFloat(image.width), 26 / CGFloat(image.height))
    return NSImage(
      cgImage: image,
      size: CGSize(
        width: max(1, CGFloat(image.width) * scale), height: max(1, CGFloat(image.height) * scale)))
  }

  private func makeMenuItem(_ item: AppMenuItem) -> NSMenuItem {
    let menuItem = NSMenuItem(
      title: item.title, action: #selector(menuItemChosen), keyEquivalent: item.shortcut?.key ?? "")
    // CroptCore already gives the key of the user's layout, so macOS must not translate it again.
    menuItem.allowsAutomaticKeyEquivalentLocalization = false
    menuItem.toolTip = item.help
    if let shortcut = item.shortcut {
      menuItem.keyEquivalentModifierMask = shortcut.modifiers.appKitFlags
    }
    menuItem.image =
      item.picture.map(Self.picture)
      ?? item.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
    if !item.submenu.isEmpty {
      let submenu = NSMenu()
      submenu.appearance = NSAppearance(named: .aqua)
      submenu.items = item.submenu.map(makeMenuItem)
      menuItem.submenu = submenu
      return menuItem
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
