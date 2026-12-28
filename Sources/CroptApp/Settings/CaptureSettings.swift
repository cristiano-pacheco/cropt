import CroptCore
import SwiftUI

/// The Screenshots tab.
struct CaptureSettings: View {
  let settings: AppSettings

  var body: some View {
    SettingsPage {
      SettingsSection("Selecting an Area") {
        Toggle("Show a crosshair", isOn: settings.binding(.showsCrosshair))
        Toggle("Show a magnifier", isOn: settings.binding(.showsMagnifier))
        Toggle("Freeze the screen", isOn: settings.binding(.freezesScreen))
        SettingsNote(
          "Freezing keeps menus and animations as they were when you started. It works for area "
            + "captures without the Self-Timer. Scrolling captures use only the crosshair and the "
            + "magnifier, and window captures use none of these.")
      }
      SettingsSection("File") {
        SettingsChoice(
          title: "Format", options: ImageFormat.allCases.map { ($0, $0.title) },
          chosen: settings.binding(.imageFormat))
        SettingsNote("PNG keeps every pixel exact. JPG makes smaller files.")
      }
      SettingsSection("Window Capture") {
        Toggle("Include the window’s shadow", isOn: settings.binding(.includesShadow))
        SettingsNote("What is outside the window is transparent in a PNG and white in a JPG.")
      }
      SettingsSection("Self-Timer") {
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
