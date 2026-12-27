import CroptCore
import SwiftUI

/// The Screenshots tab.
struct ScreenshotsSettings: View {
  let settings: AppSettings

  var body: some View {
    Form {
      Section("Selecting an Area") {
        Toggle("Show a crosshair", isOn: settings.binding(.showsCrosshair))
        Toggle("Show a magnifier", isOn: settings.binding(.showsMagnifier))
        Toggle("Freeze the screen", isOn: settings.binding(.freezesScreen))
        SettingsNote(
          "Freezing keeps menus and animations as they were when you started an area capture. "
            + "Scrolling captures never freeze the screen.")
      }
      Section("File") {
        Picker("Format", selection: settings.binding(.imageFormat)) {
          ForEach(ImageFormat.allCases, id: \.self) { Text($0.title) }
        }
        .pickerStyle(.segmented)
        SettingsNote("PNG keeps every pixel exact. JPG makes smaller files.")
      }
    }
  }
}
