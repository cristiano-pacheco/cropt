import AppKit
import CroptCore

/// Asks for the name of a Capture in a standard macOS alert.
@MainActor
final class NamePrompt: NameAsking {
  private let application: NSApplication

  init(application: NSApplication) {
    self.application = application
  }

  func askForName(suggesting suggestion: String) async -> String? {
    let alert = NSAlert()
    alert.messageText = "Name this capture"
    alert.informativeText = "Files you save, drag or copy from it get this name."
    let field = NSTextField(string: suggestion)
    field.frame = CGRect(x: 0, y: 0, width: 260, height: 24)
    field.setAccessibilityLabel("Name")
    alert.accessoryView = field
    alert.addButton(withTitle: "Use This Name")
    alert.addButton(withTitle: "Keep Suggested Name").keyEquivalent = "\u{1B}"  // Escape
    // So the user can type at once, over the suggestion.
    alert.window.initialFirstResponder = field
    let response = alert.runInFront(activating: application)
    return response == .alertFirstButtonReturn ? field.stringValue : nil
  }
}
