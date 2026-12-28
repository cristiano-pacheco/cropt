import AppKit
import CroptCore

/// Lets CroptCore control the real macOS application.
@MainActor
final class RunningApplication: ApplicationControlling {
  private let application: NSApplication

  init(_ application: NSApplication) {
    self.application = application
  }

  func quit() {
    application.terminate(nil)
  }
}
