import AppKit
import CroptCore
import ServiceManagement

/// The login item of Cropt in macOS. It needs no entitlement and no permission.
@MainActor
final class LoginItem: LoginItemControlling {
  /// Whether macOS opened Cropt because the user logged in. Only right while
  /// `applicationDidFinishLaunching` runs.
  static var didOpenCropt: Bool {
    let event = NSAppleEventManager.shared().currentAppleEvent
    return event?.eventID == kAEOpenApplication
      && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        == keyAELaunchedAsLogInItem
  }

  var state: LoginItemState {
    switch SMAppService.mainApp.status {
    case .enabled: .on
    case .requiresApproval: .needsApproval
    // macOS says `notFound` for an app that was never a login item.
    case .notRegistered, .notFound: .off
    @unknown default: .off
    }
  }

  func register() throws {
    try SMAppService.mainApp.register()
  }

  func unregister() throws {
    try SMAppService.mainApp.unregister()
  }

  func openSystemSettings() {
    SMAppService.openSystemSettingsLoginItems()
  }
}
