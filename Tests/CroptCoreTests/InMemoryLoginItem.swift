import CroptCore
import Foundation

/// Stands in for the login items of macOS, which outlive Cropt and which the user can change in
/// System Settings.
@MainActor
final class InMemoryLoginItem: LoginItemControlling {
  var state = LoginItemState.off
  /// Makes macOS refuse the next changes.
  var refusesChanges = false
  private(set) var isSystemSettingsOpen = false

  func register() throws {
    // As macOS does: once the user turned it off in System Settings, only the user turns it on.
    guard !refusesChanges, state != .needsApproval else {
      throw CocoaError(.featureUnsupported)
    }
    state = .on
  }

  func unregister() throws {
    guard !refusesChanges else { throw CocoaError(.featureUnsupported) }
    state = .off
  }

  func openSystemSettings() {
    isSystemSettingsOpen = true
  }
}
