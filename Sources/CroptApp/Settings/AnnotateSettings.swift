import CroptCore
import SwiftUI

/// The Annotate tab.
struct AnnotateSettings: View {
  let settings: AppSettings

  var body: some View {
    Form {
      Section("When the Editor Opens") {
        Picker("Tool", selection: startingTool) {
          ForEach(EditorTool.startingGroups, id: \.first?.id) { group in
            Section {
              ForEach(group) { tool in
                Label(tool.title, systemImage: tool.symbol).tag(tool)
              }
            }
          }
        }
        LabeledContent("Colour") {
          PaletteButtons(chosen: settings[.editorColor]) { settings[.editorColor] = $0 }
        }
        Picker("Size of marks", selection: settings.binding(.editorStep)) {
          ForEach(MarkStep.allCases, id: \.self) { Text($0.title) }
        }
        Toggle("Outline and shadow on marks", isOn: settings.binding(.outlinesMarks))
        SettingsNote(
          "Sizes follow the size of the image. The outline keeps marks visible on dark and "
            + "colourful images. Changes in an open Editor last until you close it.")
      }
    }
  }

  private var startingTool: Binding<EditorTool> {
    Binding(get: { settings.editorStartingTool }, set: { settings.editorStartingTool = $0 })
  }
}
