import CroptCore

/// Stands in for the user's keyboard, which has a US layout until a test changes it.
@MainActor
final class InMemoryKeyboard: KeyboardReading {
  /// What each key types alone, by key code. The codes are those of Apple's `Events.h`.
  var characters: [UInt16: String] = [
    0: "a", 6: "z", 8: "c", 12: "q", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 84: "2",
  ]
  var systemShortcuts: Set<KeyCombination> = []

  func character(for keyCode: UInt16) -> String? {
    characters[keyCode]
  }
}

extension KeyCombination {
  static let optionShift4 = KeyCombination(keyCode: 21, modifiers: [.option, .shift])
  static let optionShift5 = KeyCombination(keyCode: 23, modifiers: [.option, .shift])
  static let optionShift6 = KeyCombination(keyCode: 22, modifiers: [.option, .shift])
  static let controlOption7 = KeyCombination(keyCode: 26, modifiers: [.control, .option])
  static let controlOption8 = KeyCombination(keyCode: 28, modifiers: [.control, .option])
}
