/// Why Cropt does not accept some keys as a shortcut.
enum ShortcutRefusal: Equatable {
  /// They are keys the user needs for typing.
  case needsModifier
  /// Almost every app uses them in its own menus.
  case usedByApps
  /// macOS reacts to them itself.
  case usedByMacOS
  /// Another shortcut of Cropt has them.
  case usedBy(CaptureStart)
  /// They looked fine, but macOS did not let Cropt listen for them.
  case notRegistered

  /// What the user reads. `keys` is the name of the keys that were pressed.
  func text(keys: String) -> String {
    switch self {
    case .needsModifier:
      "Hold ⌘, ⌥ or ⌃ too. Without one of them you could no longer type with that key."
    case .usedByApps:
      "\(keys) is for the menus of the app in front. Add ⌥ or ⌃, or press other keys."
    case .usedByMacOS:
      "macOS uses \(keys). Press other keys."
    case .usedBy(let other):
      "\(other.title) already uses \(keys). Press other keys, or remove that shortcut first."
    case .notRegistered:
      "macOS did not accept \(keys). Another app may be using it. Press other keys."
    }
  }
}
