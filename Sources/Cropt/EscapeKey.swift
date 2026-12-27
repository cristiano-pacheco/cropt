import Carbon.HIToolbox

/// Listens for Escape while any app is in front, without a permission.
///
/// While it listens, Escape reaches only Cropt and not the app in use, so listen only for as long
/// as the user can see what Escape cancels. The other ways to notice the key need the Accessibility
/// or Input Monitoring permission, or take the keyboard from the app in use.
///
/// Carbon is a C API, so every `unsafe` call this needs stays in this file.
///
/// `@safe` because the two Carbon references below never leave this class, and Carbon forgets the
/// address of this object before the object goes away.
@MainActor
@safe
final class EscapeKey {
  private static let signature: OSType = 0x4352_4553  // "CRES", unlike the global shortcuts.

  private let pressed: () -> Void
  private var handler: EventHandlerRef?
  private var hotKey: EventHotKeyRef?

  /// Calls `pressed` for every Escape between `start` and `stop`.
  init(pressed: @escaping () -> Void) {
    self.pressed = pressed
  }

  isolated deinit {
    stop()
  }

  /// Starts listening. Returns `false` when macOS refuses, and then Escape works as usual.
  func start() -> Bool {
    stop()
    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let address = unsafe Unmanaged.passUnretained(self).toOpaque()
    // The newest handler is asked first, so this one passes on every key that is not its own.
    let installed = unsafe InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, address in
        guard let address = unsafe address else { return OSStatus(eventNotHandledErr) }
        var id = EventHotKeyID()
        let status = unsafe GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &id)
        guard status == noErr, id.signature == EscapeKey.signature else {
          return OSStatus(eventNotHandledErr)
        }
        let key = unsafe Unmanaged<EscapeKey>.fromOpaque(address).takeUnretainedValue()
        // Carbon calls application handlers on the main thread.
        MainActor.assumeIsolated { key.pressed() }
        return noErr
      }, 1, &eventType, address, &handler)
    let registered = unsafe RegisterEventHotKey(
      UInt32(kVK_Escape), 0, EventHotKeyID(signature: Self.signature, id: 0),
      GetApplicationEventTarget(), 0, &hotKey)
    guard installed == noErr, registered == noErr else {
      stop()
      return false
    }
    return true
  }

  /// Stops listening, and gives Escape back to the app in use.
  func stop() {
    if let hotKey = unsafe hotKey { unsafe UnregisterEventHotKey(hotKey) }
    if let handler = unsafe handler { unsafe RemoveEventHandler(handler) }
    unsafe hotKey = nil
    unsafe handler = nil
  }
}
