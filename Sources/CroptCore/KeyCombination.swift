/// The physical keys of a shortcut that works while any app is in front.
///
/// It says where the main key is, not what it types, because that is what macOS listens for. What
/// the user reads comes from their keyboard layout.
public struct KeyCombination: Hashable, Codable, Sendable {
  /// The number macOS gives the main key. It is the same in every keyboard layout.
  public let keyCode: UInt16
  /// The keys to hold down.
  public let modifiers: Set<Shortcut.Modifier>

  /// Describes the keys the user holds and presses.
  public init(keyCode: UInt16, modifiers: Set<Shortcut.Modifier>) {
    self.keyCode = keyCode
    self.modifiers = modifiers
  }

  /// Escape without modifiers. It always cancels, so it can never be a shortcut.
  public static let escape = KeyCombination(keyCode: SpecialKey.escapeCode, modifiers: [])

  /// Whether the user can still type everything while Cropt listens for these keys.
  var leavesTypingAlone: Bool {
    !modifiers.isDisjoint(with: [.command, .option, .control])
  }
}
