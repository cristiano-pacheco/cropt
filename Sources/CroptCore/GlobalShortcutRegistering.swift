/// What Cropt needs from macOS to react to keys while any app is in front.
@MainActor
public protocol GlobalShortcutRegistering: AnyObject {
  /// Listens for `shortcuts` and for no others, from now on. Returns those macOS refused.
  func register(_ shortcuts: [GlobalShortcut]) -> [GlobalShortcut]
}
