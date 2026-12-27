import Carbon.HIToolbox
import CroptCore
import os

/// Listens for shortcuts while any app is in front.
///
/// Carbon does this without asking the user for a permission. It is a C API, so every
/// `unsafe` call it needs stays in this file. The object must stay alive as long as the app runs.
@MainActor
final class GlobalShortcuts: GlobalShortcutRegistering {
  /// Called when the user presses a shortcut. Set it before registering any.
  var perform: ((AppCommand) -> Void)?

  private static let signature: OSType = 0x4352_5054  // "CRPT"

  /// The registered shortcuts, by the number Carbon sends back.
  private var registered: [UInt32: Registration] = [:]
  /// Never used twice, so a late key press cannot start the command of a newer shortcut.
  private var nextID: UInt32 = 1
  private var hasHandler = false

  func register(_ shortcuts: [GlobalShortcut]) -> [GlobalShortcut] {
    unregisterAll()
    installHandlerIfNeeded()
    guard hasHandler else { return shortcuts }
    // One shortcut that fails does not stop the others.
    return shortcuts.filter { !register($0) }
  }

  private func unregisterAll() {
    for registration in registered.values {
      let status = registration.remove()
      if status != noErr { Logger().error("Could not remove a global shortcut: \(status)") }
    }
    registered.removeAll()
  }

  private func register(_ shortcut: GlobalShortcut) -> Bool {
    var modifiers = 0
    for modifier in shortcut.keys.modifiers {
      switch modifier {
      case .command: modifiers |= cmdKey
      case .control: modifiers |= controlKey
      case .option: modifiers |= optionKey
      case .shift: modifiers |= shiftKey
      }
    }
    let id = nextID
    nextID += 1
    var reference: EventHotKeyRef?
    let status = unsafe RegisterEventHotKey(
      UInt32(shortcut.keys.keyCode), UInt32(modifiers),
      EventHotKeyID(signature: Self.signature, id: id), GetApplicationEventTarget(), 0, &reference)
    guard status == noErr, let reference = unsafe reference else {
      Logger().error("Could not register a global shortcut: \(status)")
      return false
    }
    registered[id] = unsafe Registration(reference: reference, command: shortcut.command)
    return true
  }

  private func installHandlerIfNeeded() {
    guard !hasHandler else { return }
    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    // Carbon hands this address back on every key press. It stays valid because the app keeps
    // this object until it quits.
    let address = unsafe Unmanaged.passUnretained(self).toOpaque()
    let status = unsafe InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, address in
        guard let address = unsafe address else { return OSStatus(eventNotHandledErr) }
        var hotKey = EventHotKeyID()
        let status = unsafe GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
        guard status == noErr else { return status }
        let id = hotKey.id
        let shortcuts = unsafe Unmanaged<GlobalShortcuts>.fromOpaque(address).takeUnretainedValue()
        // Carbon calls application handlers on the main thread.
        MainActor.assumeIsolated { shortcuts.pressed(id: id) }
        return noErr
      }, 1, &eventType, address, nil)
    hasHandler = status == noErr
    if !hasHandler { Logger().error("Could not listen for global shortcuts: \(status)") }
  }

  private func pressed(id: UInt32) {
    guard let command = registered[id]?.command else { return }
    perform?(command)
  }
}

/// One shortcut Carbon listens for.
///
/// `@safe`, because the reference is private and only goes back to Carbon, once.
@safe
private struct Registration {
  let command: AppCommand
  private let reference: EventHotKeyRef

  init(reference: EventHotKeyRef, command: AppCommand) {
    self.command = command
    unsafe self.reference = reference
  }

  func remove() -> OSStatus {
    unsafe UnregisterEventHotKey(reference)
  }
}
