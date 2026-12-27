import CroptCore
import SwiftUI

/// The General tab.
struct GeneralSettings: View {
  let controller: AppController

  var body: some View {
    Form {
      BehaviorSection(controller: controller)
      AfterCaptureSection(settings: controller.settings)
      Section("Saving") {
        LabeledContent("Save captures in") {
          Button("Choose…") {
            Task { await controller.chooseSaveFolder() }
          }
        }
        SettingsNote(folderDescription)
          .textSelection(.enabled)
      }
      Section("Copying") {
        Picker("Copy as", selection: controller.settings.binding(.copyMode)) {
          ForEach(CopyMode.allCases, id: \.self) { Text($0.title) }
        }
        SettingsNote(
          "Some apps take only images, and others, such as Finder, only files. A copied file can "
            + "be pasted until you copy something else or quit Cropt.")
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
