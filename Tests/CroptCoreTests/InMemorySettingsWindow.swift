import CroptCore

/// Stands in for the settings window.
@MainActor
final class InMemorySettingsWindow: SettingsPresenting {
  private(set) var isOpen = false

  func showSettings() {
    isOpen = true
  }
}
