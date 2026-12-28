import CroptCore
import SwiftUI

/// The Annotate tab.
struct AnnotateSettings: View {
  let settings: AppSettings

  var body: some View {
    SettingsPage {
      SettingsSection("When the Editor Opens") {
        SettingsMenu(title: "Start with", groups: startingTools, chosen: startingTool)
        LabeledContent("Colour") {
          PaletteButtons(chosen: settings[.editorColor]) { settings.chooseEditorColor($0) }
        }
        SettingsMenu(
          title: "Size of marks",
          groups: [MarkStep.allCases.map { .init(value: $0, title: $0.title) }], chosen: step)
        Toggle("Outline and shadow on marks", isOn: settings.binding(.outlinesMarks))
        SettingsNote(
          "Sizes follow the size of the image. The outline keeps marks visible on dark and "
            + "colourful images. Cropt remembers the colour, size and style you used last.")
      }
    }
  }

  private var startingTools: [[SettingsMenu<EditorTool?>.Option]] {
    [[.init(value: nil, title: "Last used")]]
      + EditorTool.startingGroups.map { group in
        group.map { .init(value: $0, title: $0.title, symbol: $0.symbol) }
      }
  }

  private var startingTool: Binding<EditorTool?> {
    Binding(get: { settings.editorFixedTool }, set: { settings.editorFixedTool = $0 })
  }

  private var step: Binding<MarkStep> {
    Binding(get: { settings[.editorStep] }, set: { settings.chooseEditorStep($0) })
  }
}
