import CroptCore
import SwiftUI

/// The Quick Access tab.
struct QuickAccessSettings: View {
  let settings: AppSettings

  var body: some View {
    SettingsPage {
      SettingsSection("Thumbnails") {
        SettingsMenu(
          title: "Corner of the screen", value: settings[.quickAccessCorner].title
        ) {
          Picker("Corner of the screen", selection: settings.binding(.quickAccessCorner)) {
            ForEach(ScreenCorner.allCases, id: \.self) { Text($0.title) }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        }
        SettingsChoice(
          title: "Size", options: ThumbnailSize.allCases.map { ($0, $0.title) },
          chosen: settings.binding(.thumbnailSize))
        SettingsNote(
          "Thumbnails already on screen move at once. They appear on the display you captured.")
      }
      SettingsSection("Afterwards") {
        Toggle(
          "Close after copying, saving or dropping", isOn: settings.binding(.closesAfterExport))
        SettingsNote(
          "The thumbnail and the editor close, and you can bring them back for an hour. Hold ⌥ while you click to do the opposite once."
        )
      }
    }
  }
}
