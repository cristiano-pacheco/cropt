import CroptCore
import SwiftUI

/// The Annotate tab.
struct AnnotateSettings: View {
  let settings: AppSettings

  var body: some View {
    SettingsPage {
      SettingsSection("When the Editor Opens") {
        SettingsMenu(
          title: "Start with", value: settings.editorFixedTool?.title ?? "Last used",
          symbol: settings.editorFixedTool?.symbol
        ) {
          Picker("Start with", selection: startingTool) {
            Text("Last used").tag(EditorTool?.none)
            ForEach(EditorTool.startingGroups, id: \.first?.id) { group in
              Section {
                ForEach(group) { tool in
                  Label(tool.title, systemImage: tool.symbol).tag(EditorTool?.some(tool))
                }
              }
            }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        }
        LabeledContent("Colour") {
          PaletteButtons(chosen: settings[.editorColor]) { settings.chooseEditorColor($0) }
        }
        SettingsMenu(title: "Size of marks", value: settings[.editorStep].title) {
          Picker("Size of marks", selection: step) {
            ForEach(MarkStep.allCases, id: \.self) { Text($0.title) }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        }
        Toggle("Outline and shadow on marks", isOn: settings.binding(.outlinesMarks))
        SettingsNote(
          "Sizes follow the size of the image. The outline keeps marks visible on dark and "
            + "colourful images. Cropt remembers the colour, size and style you used last.")
      }
    }
  }

  private var startingTool: Binding<EditorTool?> {
    Binding(get: { settings.editorFixedTool }, set: { settings.editorFixedTool = $0 })
  }

  private var step: Binding<MarkStep> {
    Binding(get: { settings[.editorStep] }, set: { settings.chooseEditorStep($0) })
  }
}
