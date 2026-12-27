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
                Label(tool.title, systemImage: tool.symbol).tag(tool.id)
              }
            }
          }
        }
        LabeledContent("Colour") {
          PaletteButtons(chosen: settings[.editorColor]) { settings[.editorColor] = $0 }
        }
        if let sizes = StyleControls.colorAndThickness.sizes {
          Picker(sizes.title, selection: settings.binding(.editorThickness)) {
            ForEach(sizes.values, id: \.self) { Text("\(Int($0)) pixels") }
          }
        }
        SettingsNote(
          "Changes in an open Editor last until you close it. Tools with a colour or size of their "
            + "own keep it.")
      }
    }
  }

  private var startingTool: Binding<EditorTool.ID> {
    Binding(
      get: { settings.editorStartingTool.id },
      set: { id in
        guard let tool = EditorTool.all.first(where: { $0.id == id }) else { return }
        settings.editorStartingTool = tool
      })
  }
}
