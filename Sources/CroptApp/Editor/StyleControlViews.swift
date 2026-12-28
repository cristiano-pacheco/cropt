import CroptCore
import SwiftUI

/// What can be changed about the selected Annotation, or else about the next one. It shows what the
/// kind offers in its `controls`, so a new kind needs no change here.
struct StyleOptions: View {
  let editor: Editor

  var body: some View {
    let controls = editor.styleControls
    HStack(spacing: 6) {
      if controls.hasColor {
        PaletteButtons(chosen: editor.style.color) { color in editor.restyle { $0.color = color } }
        ToolbarSeparator()
      }
      if let sizes = controls.sizes {
        // Dimmed instead of hidden, so the buttons beside them do not move.
        sizeButtons(sizes)
          .disabled(!controls.offersSizes(for: editor.style))
          .opacity(controls.offersSizes(for: editor.style) ? 1 : 0.3)
        ToolbarSeparator()
      }
      ForEach(controls.choices, id: \.self) { choice in
        HStack(spacing: 2) {
          ForEach(choice.options, id: \.self) { option in
            IconButton(
              option.title, symbol: option.symbol, isChosen: editor.style[choice] == option
            ) { editor.restyle { $0[choice] = option } }
          }
        }
        ToolbarSeparator()
      }
      if let advice = controls.advice {
        Text(advice)
          .font(.system(size: 12))
          .lineLimit(2)
          .help(advice)
      }
      if editor.selectedAnnotation != nil {
        IconButton("Delete (⌫)", symbol: "trash") { editor.deleteSelection() }
      }
    }
  }

  private func sizeButtons(_ sizes: StyleControls.Sizes) -> some View {
    HStack(spacing: 2) {
      ForEach(Array(sizes.options.enumerated()), id: \.element) { index, size in
        let title = "\(sizes.title): \(size.title)"
        ToolbarButton(title, isChosen: editor.style.thickness == size.value) {
          editor.restyle { $0.thickness = size.value }
        } label: {
          // Larger from one to the next, but not as large as on the image.
          let side = 4 + 2.5 * CGFloat(index)
          Circle().fill(.black).frame(width: side, height: side)
        }
      }
    }
  }
}
