import CroptCore
import Foundation

/// Stands in for where macOS keeps settings. It outlives one `InMemoryCropt`, as a disk does.
@MainActor
final class InMemorySettings: SettingsStoring {
  private var values: [String: Data] = [:]

  func data(for name: String) -> Data? {
    values[name]
  }

  func set(_ data: Data, for name: String) {
    values[name] = data
  }
}
