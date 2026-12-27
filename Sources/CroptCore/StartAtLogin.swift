import Observation

/// Whether macOS opens Cropt when the user logs in.
public enum LoginItemState: Equatable, Sendable {
  /// macOS opens Cropt at login.
  case on
  /// macOS does not, and Cropt can turn it on.
  case off
  /// Off, and only the user can turn it on, in System Settings.
  case needsApproval
}

/// What Cropt needs from the login items of macOS.
@MainActor
public protocol LoginItemControlling: AnyObject {
  /// What macOS does now. The user can change it in System Settings.
  var state: LoginItemState { get }
  /// Asks macOS to open Cropt at login.
  func register() throws
  /// Asks macOS to stop opening Cropt at login.
  func unregister() throws
  /// Shows the login items in System Settings.
  func openSystemSettings()
}

/// Lets the user choose whether Cropt starts at login.
///
/// macOS remembers the choice, so Cropt keeps no copy that could be wrong.
@MainActor
@Observable
public final class StartAtLogin {
  /// What macOS said last. `refresh` asks again.
  public private(set) var state: LoginItemState

  private let loginItem: any LoginItemControlling
  private let messages: any MessagePresenting

  init(loginItem: any LoginItemControlling, messages: any MessagePresenting) {
    self.loginItem = loginItem
    self.messages = messages
    state = loginItem.state
  }

  /// Reads the state again. Call it when the user may be back from System Settings.
  public func refresh() {
    state = loginItem.state
  }

  /// Turns starting at login on or off. When only the user can turn it on, opens the place for it.
  public func change(isOn: Bool) async {
    // The new state tells whether it worked. An error does not: macOS also gives one when it was on
    // or off already.
    if isOn { try? loginItem.register() } else { try? loginItem.unregister() }
    refresh()
    if isOn, state == .needsApproval {
      loginItem.openSystemSettings()
    } else if isOn != (state == .on), await messages.present(.startAtLoginFailed) {
      loginItem.openSystemSettings()
    }
  }

  /// Opens the login items in System Settings.
  public func openSystemSettings() {
    loginItem.openSystemSettings()
  }
}
