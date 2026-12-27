import CroptCore

/// Listens for the user's shortcuts while any app is in front.
@MainActor
final class GlobalShortcuts: GlobalShortcutRegistering {
  /// Called when the user presses a shortcut. Set it before registering any.
  var perform: ((AppCommand) -> Void)?

  private let hotKeys: any HotKeyListening
  private var registered: [HotKeyID] = []

  init(hotKeys: any HotKeyListening) {
    self.hotKeys = hotKeys
  }

  func register(_ shortcuts: [GlobalShortcut]) -> [GlobalShortcut] {
    // Only its own: a running Self-Timer keeps listening for Escape.
    registered.forEach(hotKeys.stopListening)
    registered = []
    // One shortcut that fails does not stop the others.
    return shortcuts.filter { shortcut in
      let id = hotKeys.listen(for: shortcut.keys) { [weak self] in
        self?.perform?(shortcut.command)
      }
      if let id { registered.append(id) }
      return id == nil
    }
  }
}
