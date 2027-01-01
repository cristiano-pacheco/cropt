import AppKit
import OSLog

extension NSApplication {
  /// Tells the next Cropt that no user opened it. A sandboxed app cannot give another one arguments.
  private static let mark = "startedAgainAt"

  /// Opens another Cropt without taking the focus, and then ends this one. When macOS refuses, this
  /// one stays.
  func startAgain() async {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = false
    configuration.addsToRecentItems = false
    configuration.createsNewApplicationInstance = true
    UserDefaults.standard.set(Date.now, forKey: Self.mark)
    do {
      _ = try await NSWorkspace.shared.openApplication(
        at: Bundle.main.bundleURL, configuration: configuration)
      terminate(nil)
    } catch {
      UserDefaults.standard.removeObject(forKey: Self.mark)
      Logger(category: "FreshStart").error("Cropt could not start again: \(error)")
    }
  }

  /// Whether Cropt just started itself again. Says so only once.
  static func takeStartedAgain() -> Bool {
    let date = UserDefaults.standard.object(forKey: mark) as? Date
    UserDefaults.standard.removeObject(forKey: mark)
    return date.map { abs($0.timeIntervalSinceNow) < 60 } ?? false
  }

  /// Whether the user has a window, a question or a menu of Cropt open, also in the Dock.
  var hasOpenWindow: Bool {
    modalWindow != nil || RunLoop.main.currentMode == .eventTracking
      || windows.contains { $0.isOfCropt && ($0.isVisible || $0.isMiniaturized) }
  }
}

extension NSWindow {
  /// Whether it is not the one that macOS makes for the icon in the menu bar.
  var isOfCropt: Bool { level != .statusBar || self is FloatingPanel }
}
