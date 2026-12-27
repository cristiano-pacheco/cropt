/// A combination of keys as a menu shows it. See `KeyCombination` for the physical keys.
public struct Shortcut: Equatable, Sendable {
  /// A key held down together with the main key.
  ///
  /// The names are kept in the user's settings, so never change them.
  public enum Modifier: String, Codable, Sendable {
    /// The Command key (⌘).
    case command
    /// The Control key (⌃).
    case control
    /// The Option key (⌥).
    case option
    /// The Shift key (⇧).
    case shift
  }

  /// The main key, written as the character it types without modifiers, such as `4` or `q`.
  public let key: String
  /// The keys to hold down.
  public let modifiers: Set<Modifier>
}

/// A shortcut that works while any app is in front.
public struct GlobalShortcut: Equatable, Sendable {
  /// The keys the user presses.
  public let keys: KeyCombination
  /// What happens when the user presses them.
  public let command: AppCommand
}
