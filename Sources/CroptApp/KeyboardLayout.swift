import Carbon.HIToolbox

/// Reads what the keys type in the keyboard layout the user chose.
///
/// It needs no permission. It is a C API, so every `unsafe` call it needs stays in this file.
@MainActor
enum KeyboardLayout {
  /// What a key types without modifiers, or `nil` when it types nothing.
  static func character(for keyCode: UInt16) -> String? {
    guard let source = unsafe TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else {
      return nil
    }
    // The layout and its bytes belong to `source`, so it must not go away while they are read.
    return withExtendedLifetime(source) {
      guard
        let property = unsafe TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
      else { return nil }
      let layout = unsafe Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
      return withExtendedLifetime(layout) { character(for: keyCode, in: layout) }
    }
  }

  private static func character(for keyCode: UInt16, in layout: CFData) -> String? {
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
}
