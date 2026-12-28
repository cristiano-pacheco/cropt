import CroptCore
import SwiftUI

/// The General tab.
struct GeneralSettings: View {
  let controller: AppController

  var body: some View {
    SettingsPage {
      BehaviorSection(controller: controller)
      AfterCaptureSection(settings: controller.settings)
      SettingsSection("Saving") {
        LabeledContent("Save captures in") {
          PillButton(title: "Choose…") {
            Task { await controller.chooseSaveFolder() }
          }
        }
        SettingsNote(folderDescription)
          .textSelection(.enabled)
      }
      SettingsSection("Copying") {
        SettingsMenu(
          title: "Copy as",
          groups: [CopyMode.allCases.map { .init(value: $0, title: $0.title) }],
          chosen: controller.settings.binding(.copyMode))
        SettingsNote(
          "Some apps take only images, and others, such as Finder, only files. A copied file can "
            + "be pasted until you copy something else or quit Cropt.")
        Toggle(
          "Offer copies to your other Apple devices",
          isOn: controller.settings.binding(.offersCopiesToOtherDevices))
      }
    }
  }

  private var folderDescription: String {
    guard let folder = controller.settings[.saveFolder] else {
      return "The Desktop. Cropt asks you to confirm it the first time you save."
    }
    return folder.path
  }
}
