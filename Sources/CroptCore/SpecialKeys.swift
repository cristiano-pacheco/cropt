/// A key that is not named after what it types.
struct SpecialKey {
  /// What the user reads, such as `F5`.
  let name: String
  /// What a menu needs to show the key and react to it.
  let character: String

  private init(_ name: String, _ character: String) {
    self.name = name
    self.character = character
  }

  static let tabCode: UInt16 = 48
  static let escapeCode: UInt16 = 53

  /// The special keys by key code. The codes come from Apple's `Events.h`, and the characters of
  /// the function and arrow keys from `NSEvent.h`.
  static let byKeyCode: [UInt16: SpecialKey] = [
    36: SpecialKey("↩", "\r"), tabCode: SpecialKey("⇥", "\t"), 49: SpecialKey("Space", " "),
    51: SpecialKey("⌫", "\u{8}"), escapeCode: SpecialKey("Esc", "\u{1B}"),
    117: SpecialKey("⌦", "\u{7F}"),

    123: SpecialKey("←", "\u{F702}"), 124: SpecialKey("→", "\u{F703}"),
    125: SpecialKey("↓", "\u{F701}"), 126: SpecialKey("↑", "\u{F700}"),
    115: SpecialKey("↖", "\u{F729}"), 119: SpecialKey("↘", "\u{F72B}"),
    116: SpecialKey("⇞", "\u{F72C}"), 121: SpecialKey("⇟", "\u{F72D}"),

    122: SpecialKey("F1", "\u{F704}"), 120: SpecialKey("F2", "\u{F705}"),
    99: SpecialKey("F3", "\u{F706}"), 118: SpecialKey("F4", "\u{F707}"),
    96: SpecialKey("F5", "\u{F708}"), 97: SpecialKey("F6", "\u{F709}"),
    98: SpecialKey("F7", "\u{F70A}"), 100: SpecialKey("F8", "\u{F70B}"),
    101: SpecialKey("F9", "\u{F70C}"), 109: SpecialKey("F10", "\u{F70D}"),
    103: SpecialKey("F11", "\u{F70E}"), 111: SpecialKey("F12", "\u{F70F}"),
    105: SpecialKey("F13", "\u{F710}"), 107: SpecialKey("F14", "\u{F711}"),
    113: SpecialKey("F15", "\u{F712}"), 106: SpecialKey("F16", "\u{F713}"),
    64: SpecialKey("F17", "\u{F714}"), 79: SpecialKey("F18", "\u{F715}"),
    80: SpecialKey("F19", "\u{F716}"), 90: SpecialKey("F20", "\u{F717}"),

    82: SpecialKey("Keypad 0", "0"), 83: SpecialKey("Keypad 1", "1"),
    84: SpecialKey("Keypad 2", "2"), 85: SpecialKey("Keypad 3", "3"),
    86: SpecialKey("Keypad 4", "4"), 87: SpecialKey("Keypad 5", "5"),
    88: SpecialKey("Keypad 6", "6"), 89: SpecialKey("Keypad 7", "7"),
    91: SpecialKey("Keypad 8", "8"), 92: SpecialKey("Keypad 9", "9"),
    65: SpecialKey("Keypad .", "."), 67: SpecialKey("Keypad *", "*"),
    69: SpecialKey("Keypad +", "+"), 75: SpecialKey("Keypad /", "/"),
    78: SpecialKey("Keypad -", "-"), 81: SpecialKey("Keypad =", "="),
    71: SpecialKey("Keypad Clear", "\u{F739}"), 76: SpecialKey("Keypad Enter", "\u{3}"),
  ]
}
