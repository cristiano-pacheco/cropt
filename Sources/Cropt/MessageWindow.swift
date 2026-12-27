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
    let alert = NSAlert()
    alert.messageText = message.title
    alert.informativeText = message.text
    alert.window.appearance = NSAppearance(named: .aqua)
    // Cropt can be started from any app, so the alert has to show above full-screen apps too.
    alert.window.level = .floating
    alert.window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    if let actionTitle = message.actionTitle {
      alert.addButton(withTitle: actionTitle)
      alert.addButton(withTitle: "Not Now")
    } else {
      alert.addButton(withTitle: "OK")
    }

    // A menu bar app is never in front by itself, so the alert could open behind other windows.
    application.activate()
    let response = alert.runModal()
    return message.actionTitle != nil && response == .alertFirstButtonReturn
  }
}
