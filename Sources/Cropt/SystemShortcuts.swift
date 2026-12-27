import Carbon.HIToolbox
import CroptCore
import os

/// Reads the shortcuts macOS keeps for itself, as they are in System Settings now.
///
/// It needs no permission. It is a C API, so every `unsafe` call it needs stays in this file.
@MainActor
enum SystemShortcuts {
  /// The shortcuts that are turned on. Empty when macOS does not give them, and then Cropt can only
  /// refuse the keys it knows by itself.
  static func enabled() -> Set<KeyCombination> {
    var list: Unmanaged<CFArray>?
    let status = unsafe CopySymbolicHotKeys(&list)
    guard status == noErr, let entries = unsafe list?.takeRetainedValue() as? [[String: Any]] else {
      Logger(category: "Shortcuts").error("Could not read the shortcuts of macOS: \(status)")
      return []
    }
    return Set(entries.compactMap(enabledShortcut))
  }

  private static func enabledShortcut(_ entry: [String: Any]) -> KeyCombination? {
    guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
      let code = entry[kHISymbolicHotKeyCode] as? Int, let keyCode = UInt16(exactly: code),
      let flags = entry[kHISymbolicHotKeyModifiers] as? Int
    else { return nil }
    return KeyCombination(keyCode: keyCode, modifiers: Set(carbonFlags: flags))
  }
}
