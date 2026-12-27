import CroptCore
import SwiftUI

/// The Screenshots tab.
struct ScreenshotsSettings: View {
  let settings: AppSettings

  var body: some View {
    Form {
      Section("File") {
        Picker("Format", selection: settings.binding(.imageFormat)) {
          ForEach(ImageFormat.allCases, id: \.self) { Text($0.title) }
        }
        .pickerStyle(.segmented)
        SettingsNote("PNG keeps every pixel exact. JPG makes smaller files.")
      }
      Section("Window Capture") {
        Toggle("Include the window’s shadow", isOn: settings.binding(.includesShadow))
        SettingsNote("What is outside the window is transparent in a PNG and white in a JPG.")
      }
      Section("Self-Timer") {
        let seconds = settings[.selfTimerSeconds]
        Stepper(
          "Wait \(seconds) \(seconds == 1 ? "second" : "seconds")",
          value: settings.binding(.selfTimerSeconds), in: AppSettings.selfTimerLimits)
        SettingsNote(
          "The time to prepare the screen before the capture. To include an open menu, capture an "
            + "area: a window capture shows only the window.")
      }
    }
  }
}
