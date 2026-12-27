import AppKit
import Carbon.HIToolbox

/// Checks that global shortcuts using only Option and Shift work inside the App Sandbox.
///
/// Registering is not enough: some macOS versions accept a shortcut that then never fires. So the
/// probe also waits for a real key press.
@MainActor
enum HotKeyProbe {
  private static let shortcuts = [
    (id: UInt32(4), key: kVK_ANSI_4, name: "Option+Shift+4"),
    (id: UInt32(5), key: kVK_ANSI_5, name: "Option+Shift+5"),
    (id: UInt32(6), key: kVK_ANSI_6, name: "Option+Shift+6"),
  ]

  static func run(waitingFor seconds: TimeInterval) -> ProbeResult {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)

    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let handlerStatus = unsafe InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var hotKey = EventHotKeyID()
        let status = unsafe GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
        guard status == noErr else { return status }
        let id = hotKey.id
        MainActor.assumeIsolated { HotKeyProbe.fired(id: id) }
        return noErr
      }, 1, &eventType, nil, nil)
    report("InstallEventHandler: \(handlerStatus)")

    var allRegistered = handlerStatus == noErr
    for shortcut in shortcuts {
      var reference: EventHotKeyRef?
      let status = unsafe RegisterEventHotKey(
        UInt32(shortcut.key), UInt32(optionKey | shiftKey),
        EventHotKeyID(signature: 0x4352_5054, id: shortcut.id), GetApplicationEventTarget(), 0,
        &reference)
      report("register \(shortcut.name): \(status == noErr ? "ok" : "FAILED (\(status))")")
      allRegistered = allRegistered && status == noErr
    }
    guard allRegistered else { return .failed }

    report("ready: waiting \(Int(seconds)) seconds for a shortcut")
    Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
      report("fired: NOT OBSERVED")
      exit(ProbeResult.notObserved.rawValue)
    }
    application.run()
    return .failed
  }

  private static func fired(id: UInt32) {
    let name = shortcuts.first { $0.id == id }?.name ?? "unknown"
    report("fired \(name): PASSED")
    exit(ProbeResult.passed.rawValue)
  }
}
