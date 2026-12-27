import AppKit
import CroptCore

/// Connects CroptCore to macOS when the app starts.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let application: NSApplication
  private let controller: AppController
  private var menuBarIcon: MenuBarIcon?

  init(application: NSApplication) {
    self.application = application
    self.controller = AppController(application: RunningApplication(application))
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Cropt is always light with dark text, whatever the system theme.
    application.appearance = NSAppearance(named: .aqua)
    menuBarIcon = MenuBarIcon(controller: controller)
  }
}
