import AppKit
import CroptCore

/// Reads the keys the user presses in Cropt's own windows. It cannot see the keys of other apps, so
/// it needs no permission.
@MainActor
final class KeyRecorder {
  private var monitor: Any?

  /// Calls `record` for each key press until `stop`. No other part of Cropt sees those presses, so
  /// ⌘W does not close the window.
  func start(_ record: @escaping (KeyCombination) -> Void) {
    stop()
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      if !event.isARepeat {
        record(KeyCombination(keyCode: event.keyCode, modifiers: Set(event.modifierFlags)))
      }
      return nil
    }
  }

  func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
  }
}
