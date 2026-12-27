import Carbon.HIToolbox
import CroptCore

/// Reads the user's keyboard layout and the shortcuts macOS keeps for itself.
///
/// Neither needs a permission. Both are C APIs, so every `unsafe` call they need stays in this
/// file.
@MainActor
final class Keyboard: KeyboardReading {
  func character(for keyCode: UInt16) -> String? {
    guard let source = unsafe TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
      let property = unsafe TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
    else { return nil }
    // The layout belongs to `source`, which stays alive until the end of this method.
    let layout = unsafe Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
    guard let bytes = unsafe CFDataGetBytePtr(layout) else { return nil }

    var deadKeys: UInt32 = 0
    var length = 0
    var characters = [UniChar](repeating: 0, count: 4)
    let status = unsafe bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
      unsafe UCKeyTranslate(
        $0, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
        OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length,
        &characters)
    }
    guard status == noErr, length > 0 else { return nil }
    return String(decoding: characters.prefix(length), as: UTF16.self)
  }

  var systemShortcuts: Set<KeyCombination> {
    var list: Unmanaged<CFArray>?
    guard unsafe CopySymbolicHotKeys(&list) == noErr,
      let entries = unsafe list?.takeRetainedValue() as? [[String: Any]]
    else { return [] }
    return Set(entries.compactMap(Self.enabledShortcut))
  }

  private static func enabledShortcut(_ entry: [String: Any]) -> KeyCombination? {
    guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
      let code = entry[kHISymbolicHotKeyCode] as? Int, let keyCode = UInt16(exactly: code),
      let flags = entry[kHISymbolicHotKeyModifiers] as? Int
    else { return nil }
    return KeyCombination(keyCode: keyCode, modifiers: modifiers(carbonFlags: flags))
  }

  private static func modifiers(carbonFlags flags: Int) -> Set<Shortcut.Modifier> {
    var modifiers: Set<Shortcut.Modifier> = []
    if flags & cmdKey != 0 { modifiers.insert(.command) }
    if flags & controlKey != 0 { modifiers.insert(.control) }
    if flags & optionKey != 0 { modifiers.insert(.option) }
    if flags & shiftKey != 0 { modifiers.insert(.shift) }
    return modifiers
  }
}
