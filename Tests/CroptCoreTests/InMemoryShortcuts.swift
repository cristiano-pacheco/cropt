import CroptCore

/// Stands in for the part of macOS that listens for shortcuts while any app is in front.
@MainActor
final class InMemoryShortcuts: GlobalShortcutRegistering {
  /// The combinations macOS does not let Cropt have.
  var refused: Set<KeyCombination> = []
  private var registered: [GlobalShortcut] = []

  func register(_ shortcuts: [GlobalShortcut]) -> [GlobalShortcut] {
    registered = shortcuts.filter { !refused.contains($0.keys) }
    return shortcuts.filter { refused.contains($0.keys) }
  }

  /// What happens when the user presses `keys` in any app, or `nil` when nothing does.
  func command(for keys: KeyCombination) -> AppCommand? {
    registered.first { $0.keys == keys }?.command
  }
}
