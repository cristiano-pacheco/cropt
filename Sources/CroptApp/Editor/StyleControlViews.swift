import AppKit
import CroptCore
import SwiftUI

/// What can be changed about the selected Annotation, or else about the next one: its colour, its
/// size and what it looks like.
///
/// Each has its own place. One that the kind does not offer leaves it empty, so the others never
/// move. They come from the `controls` of the kind, so a new kind needs no change here.
struct StyleSlots: View {
  let editing: ImageEditing

  var body: some View {
    let controls = editing.styleControls
    HStack(spacing: 6) {
      place(Metrics.slotWidth) { if controls.hasColor { colorSlot } }
      place(Metrics.wideSlotWidth) {
        if let sizes = controls.sizes {
          sizeSlot(sizes).disabled(!controls.offersSizes(for: editing.style))
        } else if let choice = controls.sizeChoice {
          choiceSlot(choice, width: Metrics.wideSlotWidth)
        }
      }
      place(Metrics.slotWidth) {
        if let choice = controls.formChoice { choiceSlot(choice, width: Metrics.slotWidth) }
      }
    }
  }

  private func place(_ width: CGFloat, @ViewBuilder _ slot: () -> some View) -> some View {
    ZStack { slot() }.frame(width: width, height: Metrics.pillHeight)
  }

  // MARK: Colour

  private var colorSlot: some View {
    let current = editing.style.color
    let name = AnnotationColor.palette.first { $0.color == current }?.name ?? "Own colour"
    return Slot(
      title: "Colour", value: name,
      menu: PopoverMenu(
        layout: .grid(columns: 5),
        options: AnnotationColor.palette.map { name, color in
          .init(
            title: name, isChosen: color == current,
            example: { _ in AnyView(Circle().fill(Color(cgColor: color.cgColor))) },
            choose: { editing.restyle { $0.color = color } })
        })
    ) {
      Circle()
        .fill(Color(cgColor: current.cgColor))
        .strokeBorder(DesignColor.swatchEdge, lineWidth: 0.5)
        .frame(width: 14, height: 14)
    }
  }

  // MARK: Size

  private func sizeSlot(_ sizes: StyleControls.Sizes) -> some View {
    let current = editing.style.thickness
    // A handle can make a size between two of these.
    let nearest = sizes.options.indices.min {
      abs(sizes.options[$0].value - current) < abs(sizes.options[$1].value - current)
    }
    let options = Array(sizes.options.enumerated()).map { index, option in
      PopoverMenu.Option(
        title: option.title, isChosen: option.value == current,
        // The name of a font size says it all.
        example: sizes.isText
          ? nil
          : { AnyView(LineExample(step: index, color: $0).frame(width: 40, height: 20)) },
        choose: { editing.restyle { $0.thickness = option.value } })
    }
    return Slot(
      title: sizes.title, value: editing.sizeTitle ?? nearest.map { sizes.options[$0].title } ?? "",
      width: Metrics.wideSlotWidth, menu: PopoverMenu(options: options)
    ) {
      if sizes.isText {
        let title = editing.sizeTitle ?? ""
        Text(title)
          // One with a fraction has little room.
          .font(.system(size: title.count > 5 ? 11.5 : 13, weight: .medium))
          .monospacedDigit().lineLimit(1).fixedSize()
      } else {
        LineExample(step: nearest ?? 0, color: .text).frame(width: 20, height: 16)
      }
    }
  }

  // MARK: Everything else

  private func choiceSlot(_ choice: AnnotationChoice, width: CGFloat) -> some View {
    let current = editing.style[choice]
    return Slot(
      title: choice.title, value: current.title, width: width,
      menu: PopoverMenu(
        options: choice.options.map { option in
          .init(
            title: option.title, isChosen: option == current,
            example: { color in
              AnyView(
                OptionExample(
                  editing: editing, choice: choice, option: option,
                  size: CGSize(width: 52, height: 24),
                  thickness: choice == .fill ? 2 : 6, color: color))
            },
            choose: { editing.restyle { $0[choice] = option } })
        })
    ) {
      OptionExample(
        editing: editing, choice: choice, option: current, size: CGSize(width: 20, height: 20),
        thickness: choice == .fill ? 1.8 : 4.6, color: .text)
    }
  }
}

/// A line, thicker from one step to the next, but not as thick as on the image.
private struct LineExample: View {
  let step: Int
  let color: DesignColor

  var body: some View {
    let width = 1.5 + 1.5 * CGFloat(step)
    GeometryReader { space in
      Path { path in
        let area = CGRect(origin: .zero, size: space.size).insetBy(dx: width / 2, dy: width / 2)
        path.move(to: CGPoint(x: area.minX, y: area.maxY))
        path.addLine(to: CGPoint(x: area.maxX, y: area.minY))
      }
      .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
  }
}

/// What an option looks like, drawn by the Annotation itself. Without such a drawing, its symbol.
private struct OptionExample: View {
  let editing: ImageEditing
  let choice: AnnotationChoice
  let option: AnnotationChoice.Option
  let size: CGSize
  let thickness: CGFloat
  let color: DesignColor
  @Environment(\.displayScale) private var scale

  var body: some View {
    if let image = editing.example(
      of: option, for: choice, size: size, scale: scale, thickness: thickness,
      color: color.annotationColor)
    {
      Image(decorative: image, scale: scale).frame(width: size.width, height: size.height)
    } else {
      Image(systemName: option.symbol)
        .font(.design(Typeface.barIcon))
        .foregroundStyle(color)
        .frame(width: min(size.width, 24), height: size.height)
    }
  }
}

/// Leads to a safer tool. It lies on the canvas, where it cannot be overlooked.
struct AdvicePill: View {
  let editing: ImageEditing

  var body: some View {
    if let advice = editing.styleControls.advice {
      Button(advice.text) { editing.choose(advice.tool) }
        .buttonStyle(
          StatefulButtonStyle { label, state in
            label
              .font(.design(NSFont.systemFont(ofSize: 12, weight: .medium)))
              .foregroundStyle(DesignColor.accent)
              .padding(.horizontal, Metrics.Space.medium)
              .frame(height: Metrics.pillHeight)
              .background { PillShape(state: state) }
          }
        )
        .fixedSize()
        // Room for the shadow and the ring.
        .padding(Metrics.Space.small)
        .followingDisplayOptions()
    }
  }
}
