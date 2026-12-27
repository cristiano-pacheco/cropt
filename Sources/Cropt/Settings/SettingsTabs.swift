import CroptCore
import SwiftUI

/// The tabs of the settings window, from left to right. Each tab has its own file.
@MainActor
func settingsTabs(for controller: AppController) -> [SettingsTab] {
  [
    SettingsTab("General", symbol: "gearshape") { GeneralSettings(controller: controller) },
    SettingsTab("Shortcuts", symbol: "keyboard") {
      ShortcutsSettings(shortcuts: controller.shortcuts)
    },
    SettingsTab("Quick Access", symbol: "rectangle.stack") {
      QuickAccessSettings(settings: controller.settings)
    },
    SettingsTab("Screenshots", symbol: "camera.viewfinder") {
      ScreenshotsSettings(settings: controller.settings)
    },
    SettingsTab("Annotate", symbol: "pencil.and.outline") {
      AnnotateSettings(settings: controller.settings)
    },
    SettingsTab("Advanced", symbol: "slider.horizontal.3") {
      AdvancedSettings(controller: controller)
    },
    SettingsTab("About", symbol: "info.circle") { AboutSettings() },
  ]
}

extension AppSettings {
  /// Connects a control to a setting, as in `Toggle("…", isOn: settings.binding(.someSetting))`.
  func binding<Value>(_ key: SettingKey<Value>) -> Binding<Value> {
    Binding(get: { self[key] }, set: { self[key] = $0 })
  }
}

/// A short explanation inside a section. Darker than the usual grey, so it is easy to read.
struct SettingsNote: View {
  private let text: String

  init(_ text: String) {
    self.text = text
  }

  var body: some View {
    Text(text).foregroundStyle(Color(white: 0.25))
  }
}
