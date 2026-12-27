import CroptCore

/// Tells CroptCore about the user's real keyboard.
@MainActor
final class Keyboard: KeyboardReading {
  func character(for keyCode: UInt16) -> String? {
    KeyboardLayout.character(for: keyCode)
  }

  var systemShortcuts: Set<KeyCombination> {
    SystemShortcuts.enabled()
  }
}
