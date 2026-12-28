import CroptCore
import SwiftUI

/// The Advanced tab.
struct AdvancedSettings: View {
  let controller: AppController
  @FocusState private var isWriting: Bool

  var body: some View {
    SettingsPage {
      SettingsSection("File Name") {
        LabeledContent("Pattern") {
          TextField("Pattern", text: controller.settings.binding(.fileNamePattern))
            .multilineTextAlignment(.leading)
            .focused($isWriting)
            .designField(isFocused: isWriting)
            .frame(width: 280)
        }
        LabeledContent("Example") { SettingsNote(controller.exampleFileName) }
        HStack {
          SettingsNote("Cropt replaces {date} and {time} with those of the capture.")
          Spacer()
          PillButton(title: "Use Default") {
            controller.settings.reset(.fileNamePattern)
          }
        }
        Toggle("Ask for a name after each capture", isOn: controller.settings.binding(.asksForName))
      }
      SettingsSection("Exported Images") {
        Toggle("Scale to 1x", isOn: controller.settings.binding(.scalesTo1x))
        Toggle("Convert colours to sRGB", isOn: controller.settings.binding(.convertsToSRGB))
        Toggle("Add a 1 px border", isOn: controller.settings.binding(.addsBorder))
        Toggle(
          "Add “@2x” to the names of Retina files",
          isOn: controller.settings.binding(.addsRetinaSuffix))
        SettingsNote(
          "For everything you copy, save or drag. Scaling halves captures from Retina displays, so "
            + "they do not get “@2x”.")
      }
      PinSettingsSection(settings: controller.settings)
    }
  }
}
