import CroptCore

/// Stands in for the running macOS application.
@MainActor
final class InMemoryApplication: ApplicationControlling {
  private(set) var isRunning = true
  var whenQuitting: (() -> Void)?

  func quit() {
    whenQuitting?()
    isRunning = false
  }
}
