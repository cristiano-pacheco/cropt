import CroptCore

/// Stands in for the running macOS application.
@MainActor
final class InMemoryApplication: ApplicationControlling {
  private(set) var isRunning = true

  func quit() {
    isRunning = false
  }
}
