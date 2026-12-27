import AppKit
import Carbon.HIToolbox
import CroptCore

/// How macOS writes each modifier key. Its two frameworks for keys use different numbers.
private let modifierFlags: [(Shortcut.Modifier, appKit: NSEvent.ModifierFlags, carbon: Int)] = [
  (.command, .command, cmdKey), (.control, .control, controlKey), (.option, .option, optionKey),
  (.shift, .shift, shiftKey),
]

extension Set<Shortcut.Modifier> {
  /// Reads the modifiers of a key press. Caps Lock and Fn do not count.
  init(_ flags: NSEvent.ModifierFlags) {
    self.init(modifierFlags.filter { flags.contains($0.appKit) }.map(\.0))
  }

  /// Reads the modifiers Carbon gives.
  init(carbonFlags flags: Int) {
    self.init(modifierFlags.filter { flags & $0.carbon != 0 }.map(\.0))
  }

  /// The modifiers as AppKit expects them.
  var appKitFlags: NSEvent.ModifierFlags {
    NSEvent.ModifierFlags(modifierFlags.filter { contains($0.0) }.map(\.appKit))
  }

  /// The modifiers as Carbon expects them.
  var carbonFlags: Int {
    modifierFlags.filter { contains($0.0) }.reduce(0) { $0 | $1.carbon }
  }
}
