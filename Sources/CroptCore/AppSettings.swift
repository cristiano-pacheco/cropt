import Foundation
import Observation

/// Names one setting and says what it is before the user changes it.
///
/// To add a setting, write an extension like the ones in `SavingSettings.swift`. Nothing else has
/// to know about it.
public struct SettingKey<Value: Codable & Sendable>: Sendable {
  let name: String
  let defaultValue: Value

  /// Describes a setting. Never change a `name`: the user would lose what they chose.
  init(_ name: String, default defaultValue: Value) {
    self.name = name
    self.defaultValue = defaultValue
  }
}

/// What the user chose in the settings window. Every change is kept at once.
///
/// SwiftUI draws a view again when a setting it read changes, because of `@Observable`.
@MainActor
@Observable
public final class AppSettings {
  private let store: any SettingsStoring
  /// Called after every change, for what has to follow at once.
  @ObservationIgnored var whenChanged: (() -> Void)?
  /// The settings changed since Cropt opened, by name.
  private var changed: [String: any Sendable] = [:]

  init(store: any SettingsStoring) {
    self.store = store
  }

  /// Reads or changes one setting, as in `settings[.imageFormat]`.
  public subscript<Value>(key: SettingKey<Value>) -> Value {
    get {
      // Two steps, because a missing value would count as a `Value` that is itself optional.
      if let value = changed[key.name], let value = value as? Value { return value }
      // A value this version cannot read, perhaps from a newer Cropt, counts as never changed.
      guard let data = store.data(for: key.name),
        let value = try? JSONDecoder().decode(Value.self, from: data)
      else { return key.defaultValue }
      return value
    }
    set {
      changed[key.name] = newValue
      do {
        store.set(try JSONEncoder().encode(newValue), for: key.name)
      } catch {
        // Stops debug builds only: the simple values used as settings can always be encoded.
        assertionFailure("Setting \(key.name) cannot be encoded")
      }
      whenChanged?()
    }
  }

  /// Puts one setting back to what it was before the user changed it.
  public func reset<Value>(_ key: SettingKey<Value>) {
    self[key] = key.defaultValue
  }
}
