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
            .stroke(DesignColor.swatchEdge, lineWidth: 0.5)
            .frame(width: 16, height: 16)
            .padding(3)
            .overlay {
              if isChosen { Circle().stroke(DesignColor.accent, lineWidth: Metrics.focusRing) }
            }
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
