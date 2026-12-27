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
    }
  }
}
