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
        Toggle("Ask for a name after each capture", isOn: controller.settings.binding(.asksForName))
        Toggle("Add “@2x” to Retina files", isOn: controller.settings.binding(.addsRetinaSuffix))
        SettingsNote("Files from a standard display, or scaled to 1x, never get “@2x”.")
      }
      Section("Exported Images") {
        Toggle("Scale to 1x", isOn: controller.settings.binding(.scalesTo1x))
        Toggle("Convert colours to sRGB", isOn: controller.settings.binding(.convertsToSRGB))
        Toggle("Add a 1 px border", isOn: controller.settings.binding(.addsBorder))
        SettingsNote(
          "For everything you copy, save or drag. Scaling halves the width and height of captures "
            + "from Retina displays.")
      }
      PinSettingsSection(settings: controller.settings)
    }
  }
}
