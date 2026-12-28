import Carbon.HIToolbox
import CroptCore
import os

/// Names keys that Cropt listens for, to stop listening later.
struct HotKeyID: Hashable {
  let number: UInt32
}

/// What Cropt needs to notice keys while any app is in front.
@MainActor
protocol HotKeyListening: AnyObject {
  /// Calls `pressed` each time the user presses `keys`, until `stopListening`. Returns `nil` when
  /// macOS refuses, and then the keys work as usual.
  func listen(for keys: KeyCombination, pressed: @escaping () -> Void) -> HotKeyID?
  /// Gives the keys back to the app in use.
  func stopListening(_ id: HotKeyID)
}

/// Listens for keys while any app is in front, without a permission.
///
/// While Cropt listens for a key, the app in use does not get it. The other ways to do this need
/// the Accessibility or Input Monitoring permission, or take the keyboard from the app in use.
///
/// Carbon is a C API, so every `unsafe` call it needs stays in this file. Make one object and keep
/// it as long as the app runs, because Carbon keeps its address.
@MainActor
final class HotKeys: HotKeyListening {
  private static let signature: OSType = 0x4352_5054  // "CRPT"

  private var registered: [HotKeyID: Registration] = [:]
  /// Never used twice, so a late key press cannot do what a newer key does.
  private var nextNumber: UInt32 = 1
  private var hasHandler = false

  func listen(for keys: KeyCombination, pressed: @escaping () -> Void) -> HotKeyID? {
    guard installHandlerIfNeeded() else { return nil }
    let id = HotKeyID(number: nextNumber)
    nextNumber += 1
    var reference: EventHotKeyRef?
    let status = unsafe RegisterEventHotKey(
      UInt32(keys.keyCode), UInt32(keys.modifiers.carbonFlags),
      EventHotKeyID(signature: Self.signature, id: id.number), GetApplicationEventTarget(), 0,
      &reference)
    guard status == noErr, let reference = unsafe reference else {
      Logger(category: "Shortcuts").error("Could not listen for a key: \(status)")
      return nil
    }
    registered[id] = unsafe Registration(reference: reference, pressed: pressed)
    return id
  }

  func stopListening(_ id: HotKeyID) {
    guard let status = registered.removeValue(forKey: id)?.remove(), status != noErr else { return }
    Logger(category: "Shortcuts").error("Could not stop listening for a key: \(status)")
  }

  /// Returns whether Carbon tells this object about key presses.
  private func installHandlerIfNeeded() -> Bool {
    guard !hasHandler else { return true }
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
        guard status == noErr, hotKey.signature == HotKeys.signature else {
          return OSStatus(eventNotHandledErr)
        }
        let id = HotKeyID(number: hotKey.id)
        let hotKeys = unsafe Unmanaged<HotKeys>.fromOpaque(address).takeUnretainedValue()
        // Carbon calls application handlers on the main thread.
        MainActor.assumeIsolated { hotKeys.registered[id]?.pressed() }
        return noErr
      }, 1, &eventType, address, nil)
    hasHandler = status == noErr
    if !hasHandler {
      Logger(category: "Shortcuts").error("Could not listen for key presses: \(status)")
    }
    return hasHandler
  }
}

/// Keys that Carbon listens for.
///
/// `@safe`, because the reference is private and only goes back to Carbon. `stopListening` calls
/// `remove` once and forgets the registration.
@safe
private struct Registration {
  let pressed: () -> Void
  private let reference: EventHotKeyRef

  init(reference: EventHotKeyRef, pressed: @escaping () -> Void) {
    self.pressed = pressed
    unsafe self.reference = reference
  }

  func remove() -> OSStatus {
    unsafe UnregisterEventHotKey(reference)
  }
}
