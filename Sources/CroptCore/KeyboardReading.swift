/// What Cropt needs to know about the user's keyboard.
@MainActor
public protocol KeyboardReading: AnyObject {
  /// What a key types without modifiers in the user's keyboard layout, or `nil` when it types
  /// nothing.
  func character(for keyCode: UInt16) -> String?
  /// The combinations macOS itself reacts to now, such as the one that opens Spotlight.
  var systemShortcuts: Set<KeyCombination> { get }
}
