import CroptCore
import SwiftUI

/// The General tab.
struct GeneralSettings: View {
  let controller: AppController

  var body: some View {
    Form {
      Section("Saving") {
        LabeledContent("Save captures in") {
          Button("Choose…") {
            Task { await controller.chooseSaveFolder() }
          }
        }
        SettingsNote(folderDescription)
          .textSelection(.enabled)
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
