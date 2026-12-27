import Foundation

/// What Cropt needs from the place where macOS keeps settings.
@MainActor
public protocol SettingsStoring: AnyObject {
  /// Reads a setting, or returns `nil` when it was never changed.
  func data(for name: String) -> Data?
  /// Keeps a setting for the next time Cropt opens.
  func set(_ data: Data, for name: String)
}

/// What Cropt needs to show the settings window.
@MainActor
public protocol SettingsPresenting: AnyObject {
  /// Opens the settings window, or brings it to the front.
  func showSettings()
}
