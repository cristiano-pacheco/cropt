import AppKit
import Synchronization

/// Runs one scenario and ends the process.
@MainActor
enum ScenarioProcess {
  /// What the process tells the runner when it ends.
  enum Result: Int32 {
    case passed = 0
    case failed = 1
    /// It works as well as it did. The output names what does not.
    case passedWithKnownFailure = 3
  }

  /// What the user did last, for when the main thread never comes back.
  nonisolated private static let lastStep = Mutex("start Cropt")

  static func run(
    _ scenario: Scenario, scale: CGFloat, folder: URL, evidence: URL, approval: Approval?
  ) -> Never {
    // Creates the application, and it has to be this class.
    guard let application = TestApplication.shared as? TestApplication else {
      fatalError("The application was created too early")
    }
    application.setActivationPolicy(.accessory)
    // The theme of a Mac at night, because Cropt has to be light also then.
    application.appearance = NSAppearance(named: .darkAqua)
    Evidence.folder = evidence
    var scale = scale
    switch scenario.focus {
    case .quiet:
      QuietMac.turnOn()
      QuietMac.useScreen(scale: scale, size: scenario.example.map { _ in ExampleScreen.size })
    case .real:
      QuietMac.useRealScreen()
      scale = NSScreen.screens.first?.backingScaleFactor ?? 1
    }
    _ = RealMac.atStart
    turnOnAccessibility(of: application)

    let mac: TestMac
    do {
      mac = try TestMac(application: application, folder: folder, scale: scale)
      if let example = scenario.example { try mac.screen.show(example) }
    } catch {
      end(.failed, "could not prepare the test: \(error)")
    }
    let user = User(mac: mac, application: application)
    user.approval = approval
    stopWhenStuck(after: scenario.limit - 3)
    Task {
      do {
        try await user.wait(for: "Cropt to start") { mac.menuBar.menu != nil }
        try await scenario.body(user)
        try await user.finish()
      } catch let failure as Failure {
        user.keepWindows()
        end(.failed, "\(failure.place): \(failure.message)\n\(story(of: user))")
      } catch {
        user.keepWindows()
        end(.failed, "\(error)\n\(story(of: user))")
      }
      guard user.knownFailures.isEmpty else {
        end(.passedWithKnownFailure, user.knownFailures.joined(separator: "\n"))
      }
      end(.passed, "")
    }
    application.run()
    fatalError("TestApplication never stops running")
  }

  static func note(step: String) { lastStep.withLock { $0 = step } }

  private static func story(of user: User) -> String {
    "The user did this:\n" + user.steps.map { "  \($0)" }.joined(separator: "\n")
  }

  nonisolated private static func end(_ result: Result, _ message: String) -> Never {
    print(message)
    exit(result.rawValue)
  }

  /// SwiftUI describes its controls only when an assistive app asks. This is what VoiceOver does,
  /// and it needs no permission inside the own process.
  private static func turnOnAccessibility(of application: NSApplication) {
    // Its Swift name is deprecated, but nothing else sets this attribute.
    _ = unsafe application.perform(
      NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber,
      with: "AXEnhancedUserInterface")
  }

  /// The runner also stops a process that takes too long, but only this one knows the last step.
  private static func stopWhenStuck(after seconds: TimeInterval) {
    let evidence = Evidence.folder
    Thread.detachNewThread {
      Thread.sleep(forTimeInterval: seconds)
      // What every thread is doing now.
      let sample = Process()
      sample.executableURL = URL(filePath: "/usr/bin/sample")
      sample.arguments = [
        "\(getpid())", "1", "-file",
        evidence.appending(component: "stuck.txt").path(percentEncoded: false),
      ]
      // Without it, the message still has the last step.
      if (try? sample.run()) != nil { sample.waitUntilExit() }
      end(
        .failed,
        "took too long. stuck.txt has what it was doing. The last step was: "
          + lastStep.withLock { $0 })
    }
  }
}
