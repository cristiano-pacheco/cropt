import CroptCore
import SwiftUI

/// The Advanced tab.
struct AdvancedSettings: View {
  let controller: AppController

  var body: some View {
    Form {
      Section("File Name") {
        TextField("Pattern", text: controller.settings.binding(.fileNamePattern))
        LabeledContent("Example") { SettingsNote(controller.exampleFileName) }
        HStack {
          SettingsNote("Cropt replaces {date} and {time} with those of the capture.")
          Spacer()
          Button("Use Default") {
            controller.settings.reset(.fileNamePattern)
          }
        }
      }
      PinSettingsSection(settings: controller.settings)
    }
  }
}
