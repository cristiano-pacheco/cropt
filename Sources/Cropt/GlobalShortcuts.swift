import Carbon.HIToolbox
import CroptCore
import os

/// Listens for shortcuts while any app is in front.
///
/// Carbon does this without asking the user for a permission. It is a C API, so every
/// `unsafe` call it needs stays in this file.
@MainActor
final class GlobalShortcuts {
  private static let signature: OSType = 0x4352_5054  // "CRPT"

  private let perform: (AppCommand) -> Void
  /// The command of each registered shortcut. Its position is the number Carbon sends back.
  private var commands: [AppCommand] = []

  /// Registers `shortcuts`. The result must stay alive as long as the app runs.
  init(_ shortcuts: [GlobalShortcut], perform: @escaping (AppCommand) -> Void) {
    self.perform = perform
    // One shortcut that fails does not stop the others.
    let results = [installHandler()] + shortcuts.map(register)
    for status in results where status != noErr {
      // Ticket 291 tells the user. Until then the menu does everything the shortcuts do.
      Logger().error("Could not register a global shortcut: \(status)")
    }
  }

  private func installHandler() -> OSStatus {
    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    // Carbon hands this address back on every key press. It stays valid because the app keeps
    // this object until it quits.
    let address = unsafe Unmanaged.passUnretained(self).toOpaque()
    return unsafe InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, address in
        guard let address = unsafe address else { return OSStatus(eventNotHandledErr) }
        var hotKey = EventHotKeyID()
        let status = unsafe GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
        guard status == noErr else { return status }
        // `EscapeKey` has its own signature. Its last key press can arrive after it stopped.
        guard hotKey.signature == GlobalShortcuts.signature else {
          return OSStatus(eventNotHandledErr)
        }
        let id = Int(hotKey.id)
        let shortcuts = unsafe Unmanaged<GlobalShortcuts>.fromOpaque(address).takeUnretainedValue()
        // Carbon calls application handlers on the main thread.
        MainActor.assumeIsolated { shortcuts.pressed(id: id) }
        return noErr
      }, 1, &eventType, address, nil)
  }

  private func register(_ shortcut: GlobalShortcut) -> OSStatus {
    guard let keyCode = Self.keyCode(of: shortcut.keys.key) else {
      return OSStatus(paramErr)
    }
    var modifiers = 0
    for modifier in shortcut.keys.modifiers {
      switch modifier {
      case .command: modifiers |= cmdKey
      case .option: modifiers |= optionKey
      case .shift: modifiers |= shiftKey
      }
    }
    var reference: EventHotKeyRef?
    let status = unsafe RegisterEventHotKey(
      UInt32(keyCode), UInt32(modifiers),
      EventHotKeyID(signature: Self.signature, id: UInt32(commands.count)),
      GetApplicationEventTarget(), 0, &reference)
    if status == noErr { commands.append(shortcut.command) }
    return status
  }

  private func pressed(id: Int) {
    guard commands.indices.contains(id) else { return }
    perform(commands[id])
  }

  /// The number of the physical key, for the keys Cropt uses by default.
  private static func keyCode(of key: String) -> Int? {
    switch key {
    case "4": kVK_ANSI_4
    case "5": kVK_ANSI_5
    case "6": kVK_ANSI_6
    default: nil
    }
  }
}
