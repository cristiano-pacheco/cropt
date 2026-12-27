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
        colors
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

  private var colors: some View {
    HStack(spacing: 2) {
      ForEach(AnnotationColor.palette, id: \.color) { name, color in
        let isChosen = editor.style.color == color
        Button {
          editor.restyle { $0.color = color }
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

  private func sizeButtons(_ sizes: StyleControls.Sizes) -> some View {
    HStack(spacing: 2) {
      ForEach(Array(sizes.values.enumerated()), id: \.element) { index, value in
        let title = "\(sizes.title): \(Int(value)) pixels"
        ToolbarButton(title, isChosen: editor.style.thickness == value) {
          editor.restyle { $0.thickness = value }
        } label: {
          // Larger from one to the next, but not as large as on the image.
          let side = 4 + 2.5 * CGFloat(index)
          Circle().fill(.black).frame(width: side, height: side)
        }
      }
    }
  }
}

/// The proportions and the size of the crop.
struct CropOptions: View {
  let editor: Editor

  var body: some View {
    HStack(spacing: 8) {
      Picker(
        "Proportions",
        selection: Binding(
          get: { editor.content.cropRatio }, set: { editor.chooseCropRatio($0) })
      ) {
        ForEach(CropRatio.allCases) { Text($0.title).tag($0) }
      }
      .labelsHidden()
      .fixedSize()
      .help("Proportions of the crop")
      Text(verbatim: "\(Int(editor.content.crop.width)) × \(Int(editor.content.crop.height))")
        .monospacedDigit()
        .fixedSize()
        .accessibilityLabel("Size of the crop in pixels")
      Button("Reset") { editor.resetCrop() }
        .help("Show the whole image again")
        .disabled(editor.content.crop == editor.renderer.imageBounds)
    }
  }
}

/// A thin line between groups of buttons.
struct ToolbarSeparator: View {
  var body: some View {
    Rectangle().fill(Color(white: 0.8)).frame(width: 1, height: 20).padding(.horizontal, 5)
  }
}

/// A button without text. `title` is its tooltip, and VoiceOver says it.
struct ToolbarButton<Label: View>: View {
  private let title: String
  private let isChosen: Bool
  private let action: () -> Void
  private let label: Label

  init(
    _ title: String, isChosen: Bool = false, action: @escaping () -> Void,
    @ViewBuilder label: () -> Label
  ) {
    self.title = title
    self.isChosen = isChosen
    self.action = action
    self.label = label()
  }

  var body: some View {
    Button(action: action) {
      label
        .frame(width: 30, height: 28)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .background(isChosen ? Color(white: 0.85) : .clear, in: RoundedRectangle(cornerRadius: 6))
    .help(title)
    .accessibilityLabel(title)
    .accessibilityAddTraits(isChosen ? .isSelected : [])
  }
}

/// A button with only an icon.
struct IconButton: View {
  @Environment(\.isEnabled) private var isEnabled
  private let title: String
  private let symbol: String
  private let isChosen: Bool
  private let action: () -> Void

  init(_ title: String, symbol: String, isChosen: Bool = false, action: @escaping () -> Void) {
    self.title = title
    self.symbol = symbol
    self.isChosen = isChosen
    self.action = action
  }

  var body: some View {
    ToolbarButton(title, isChosen: isChosen, action: action) {
      Image(systemName: symbol)
        .font(.system(size: 15))
        .foregroundStyle(isEnabled ? .black : Color(white: 0.7))
    }
  }
}
