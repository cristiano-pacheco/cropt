import AppKit

/// A small app with one window, for the scenarios with real focus. It comes to the front when it
/// starts and each time it gets a line of text.
@MainActor
enum AnotherApp {
  static func run() -> Never {
    let application = NSApplication.shared
    application.setActivationPolicy(.regular)
    let window = NSWindow(
      contentRect: CGRect(x: 40, y: 80, width: 500, height: 300), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.title = "Another app"
    window.appearance = NSAppearance(named: .aqua)
    window.isReleasedWhenClosed = false
    let comeToFront: @MainActor @Sendable () -> Void = {
      application.activate(ignoringOtherApps: true)
      window.makeKeyAndOrderFront(nil)
    }
    FileHandle.standardInput.readabilityHandler = { input in
      // Nothing more to read: the scenario has ended.
      if input.availableData.isEmpty { exit(0) }
      DispatchQueue.main.async { comeToFront() }
    }
    DispatchQueue.main.async { comeToFront() }
    application.run()
    exit(0)
  }
}

/// `AnotherApp`, as the scenario that started it sees it.
@MainActor
final class RunningAnotherApp {
  private let process = Process()
  private let input = Pipe()

  init() throws {
    process.executableURL = Bundle.main.executableURL
    process.arguments = ["--another-app"]
    process.standardInput = input
    try process.run()
  }

  /// Whether macOS has it in front.
  var isInFront: Bool {
    NSWorkspace.shared.frontmostApplication?.processIdentifier == process.processIdentifier
  }

  func comeToFront() throws { try input.fileHandleForWriting.write(contentsOf: Data("\n".utf8)) }

  func quit() { process.terminate() }
}
