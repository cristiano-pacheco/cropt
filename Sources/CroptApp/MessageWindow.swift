import AppKit
import CroptCore

/// Shows CroptCore's messages as standard macOS alerts.
@MainActor
final class MessageWindow: MessagePresenting {
  private let application: NSApplication

  init(application: NSApplication) {
    self.application = application
  }

  func present(_ message: AppMessage) async -> Bool {
    let response = Self.alert(for: message).runInFront(activating: application)
    return message.actionTitle != nil && response == .alertFirstButtonReturn
  }

  static func alert(for message: AppMessage) -> NSAlert {
    let alert = NSAlert()
    alert.messageText = message.title
    alert.informativeText = message.text
    if let actionTitle = message.actionTitle {
      let action = alert.addButton(withTitle: actionTitle)
      let dismiss = alert.addButton(withTitle: message.dismissTitle)
      if message.isDestructive {
        // Return, the easiest key to press, must not lose anything.
        action.hasDestructiveAction = true
        action.keyEquivalent = ""
        dismiss.keyEquivalent = "\r"
      }
    } else {
      alert.addButton(withTitle: "OK")
    }
    return alert
  }
}

extension NSAlert {
  /// Shows the alert in front of every window until the user answers, light with dark text.
  func runInFront(activating application: NSApplication) -> NSApplication.ModalResponse {
    window.appearance = NSAppearance(named: .aqua)
    // Cropt can be started from any app, so the alert has to show above full-screen apps too.
    window.level = .floating
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    // A menu bar app is never in front by itself, so the alert could open behind other windows.
    application.takeFocus()
    return runModal()
  }
}
