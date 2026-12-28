import CroptCore
import SwiftUI

/// The part of the General tab that decides what happens after every Capture.
struct AfterCaptureSection: View {
  let settings: AppSettings

  var body: some View {
    Section("After a Capture") {
      ForEach(AfterCaptureAction.allCases, id: \.self) { action in
        Toggle(action.title, isOn: isOn(action))
      }
      if settings[.afterCaptureActions].isEmpty {
        Label {
          Text("Captures would be lost. Turn on at least one of these before you capture.")
            .foregroundStyle(.black)
        } icon: {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
      } else {
        SettingsNote(
          "Copying replaces what you copied before. While you work in the Editor, the thumbnail waits "
            + "and returns when you leave it. The thumbnail also appears when another action fails."
        )
      }
    }
  }

  private func isOn(_ action: AfterCaptureAction) -> Binding<Bool> {
    Binding(
      get: { settings[.afterCaptureActions].contains(action) },
      set: { isOn in
        if isOn {
          settings[.afterCaptureActions].insert(action)
        } else {
          settings[.afterCaptureActions].remove(action)
        }
      })
  }
}
