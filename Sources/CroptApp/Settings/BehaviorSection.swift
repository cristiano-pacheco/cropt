import CroptCore
import SwiftUI

/// The part of the General tab that decides how Cropt behaves on this Mac.
struct BehaviorSection: View {
  let controller: AppController

  var body: some View {
    let startAtLogin = controller.startAtLogin
    SettingsSection("Cropt") {
      Toggle("Start at login", isOn: startsAtLogin)
        // The user may be back from System Settings, where it can be changed too.
        .onAppear { startAtLogin.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
          _ in startAtLogin.refresh()
        }
      if startAtLogin.state == .needsApproval {
        HStack {
          SettingsNote("Turned off in System Settings. Only you can turn it on again, there.")
          Spacer()
          PillButton(title: "Open System Settings") { startAtLogin.openSystemSettings() }
        }
      }
      Toggle("Show the icon in the menu bar", isOn: showsMenuBarIcon)
      if !controller.showsMenuBarIcon {
        HStack {
          SettingsNote("To see these settings again, open Cropt again.")
          Spacer()
          // The menu of the icon is the only other way to quit.
          PillButton(title: "Quit Cropt") {
            Task { await controller.perform(.quit) }
          }
        }
      }
      Toggle("Play a sound after each capture", isOn: controller.settings.binding(.playsSounds))
    }
  }

  private var startsAtLogin: Binding<Bool> {
    Binding(
      get: { controller.startAtLogin.state == .on },
      set: { isOn in
        Task { await controller.startAtLogin.change(isOn: isOn) }
      })
  }

  private var showsMenuBarIcon: Binding<Bool> {
    Binding(
      get: { controller.showsMenuBarIcon },
      set: { isShown in
        Task { await controller.changeMenuBarIcon(isShown: isShown) }
      })
  }
}
