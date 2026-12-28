import CroptCore
import SwiftUI

/// The Quick Access tab.
struct QuickAccessSettings: View {
  let settings: AppSettings

  var body: some View {
    Form {
      Section("Thumbnails") {
        Picker("Corner of the screen", selection: settings.binding(.quickAccessCorner)) {
          ForEach(ScreenCorner.allCases, id: \.self) { Text($0.title) }
        }
        Picker("Size", selection: settings.binding(.thumbnailSize)) {
          ForEach(ThumbnailSize.allCases, id: \.self) { Text($0.title) }
        }
        .pickerStyle(.segmented)
        SettingsNote(
          "Thumbnails already on screen move at once. They appear on the display you captured.")
      }
      Section("Afterwards") {
        Toggle(
          "Close after copying, saving or dropping", isOn: settings.binding(.closesAfterExport))
        SettingsNote(
          "The thumbnail and the editor close, and you can bring them back for an hour. Hold ⌥ while you click to do the opposite once."
        )
      }
    }
  }
}
