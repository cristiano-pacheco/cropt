import CroptCore
import Foundation

/// Keeps settings in macOS's own settings file for Cropt, inside the sandbox container.
@MainActor
final class SettingsStore: SettingsStoring {
  private let defaults = UserDefaults.standard

  func data(for name: String) -> Data? {
    defaults.data(forKey: name)
  }

  func set(_ data: Data, for name: String) {
    defaults.set(data, forKey: name)
  }
}
