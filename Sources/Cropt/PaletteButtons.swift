import CroptCore
import SwiftUI

/// The colours for Annotations, one round button for each.
struct PaletteButtons: View {
  let chosen: AnnotationColor
  let choose: (AnnotationColor) -> Void

  var body: some View {
    HStack(spacing: 2) {
      ForEach(AnnotationColor.palette, id: \.color) { name, color in
        let isChosen = chosen == color
        Button {
          choose(color)
        } label: {
          Circle()
            .fill(Color(cgColor: color.cgColor))
            .stroke(Color(white: 0.6), lineWidth: 1)
            .frame(width: 16, height: 16)
            .padding(3)
            .overlay { if isChosen { Circle().stroke(.black, lineWidth: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
      }
    }
  }
}
