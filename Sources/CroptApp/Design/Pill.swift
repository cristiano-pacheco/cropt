import SwiftUI

/// The white, fully round shape behind most buttons.
struct PillShape: View {
  var state = ControlState.normal
  /// Blue instead of white, for the one button that finishes the work.
  var isPrimary = false
  @Environment(\.displayOptions) private var options

  var body: some View {
    let shape = Capsule(style: .circular)
    if isPrimary {
      shape.fill(state.primaryBackground).elevation(.pill)
    } else {
      shape.fill(DesignColor.surface)
        .elevation(.pill)
        .overlay { shape.fill(state.overlay) }
        .overlay {
          shape.strokeBorder(
            options.increasesContrast ? DesignColor.strongEdge : .pillEdge,
            lineWidth: options.increasesContrast ? 1 : 0.5)
        }
    }
  }
}

/// A button with a word, and maybe an icon before it.
struct PillButton: View {
  let title: String
  /// The tooltip, with the key.
  var help: String?
  var symbol: String?
  /// The colour of the icon when it is not that of the word, such as a green tick.
  var symbolColor: DesignColor?
  var isPrimary = false
  /// Shows that the work goes on. The button keeps its width and does nothing meanwhile.
  var isWorking = false
  let action: () -> Void

  var body: some View {
    Button(action: isWorking ? {} : action) {
      HStack(spacing: 6) {
        if let symbol {
          if let symbolColor {
            Image(systemName: symbol).foregroundStyle(symbolColor)
          } else {
            Image(systemName: symbol)
          }
        }
        Text(title)
      }
    }
    .buttonStyle(
      StatefulButtonStyle { label, state in
        label
          .font(.design(isPrimary ? Typeface.primaryPill : Typeface.pill))
          .foregroundStyle(color(in: state))
          .opacity(isWorking ? 0 : 1)
          .overlay { if isWorking { ProgressView().controlSize(.small) } }
          .lineLimit(1)
          .fixedSize()
          .padding(.horizontal, Metrics.Space.medium + 2)
          .frame(minWidth: Metrics.pillWidth)
          .frame(height: Metrics.pillHeight)
          .background { PillShape(state: state, isPrimary: isPrimary) }
      }
    )
    .help(help ?? title)
    // In the name, because macOS leaves out the value of a button like this one.
    .accessibilityLabel(isWorking ? "\(title) (in progress)" : title)
  }

  private func color(in state: ControlState) -> DesignColor {
    if isPrimary { return .onAccent }
    return state == .disabled ? .disabled : .text
  }
}

/// A button with only an icon. `title` is its tooltip, and VoiceOver says it.
struct IconPill: View {
  let title: String
  let symbol: String
  var isChosen = false
  var symbolColor: DesignColor?
  let action: () -> Void

  var body: some View {
    Button(action: action) { Image(systemName: symbol) }
      .buttonStyle(
        StatefulButtonStyle(isChosen: isChosen) { label, state in
          label
            .font(.design(Typeface.barIcon))
            .foregroundStyle(
              isChosen
                ? DesignColor.onAccent : state == .disabled ? .disabled : symbolColor ?? .text
            )
            .frame(width: Metrics.iconPillWidth, height: Metrics.pillHeight)
            .background {
              PillShape(state: isChosen ? .normal : state, isPrimary: isChosen)
            }
        }
      )
      .help(title)
      .accessibilityLabel(title)
      .accessibilityAddTraits(isChosen ? .isSelected : [])
  }
}

/// Two or more icons that belong together, in one pill with lines between them.
struct IconPillGroup: View {
  struct Item: Identifiable {
    let title: String
    let symbol: String
    var isEnabled = true
    let action: () -> Void
    var id: String { title }
  }

  let items: [Item]

  var body: some View {
    HStack(spacing: 0) {
      ForEach(items) { item in
        if item.id != items.first?.id { BarSeparator() }
        Button(action: item.action) { Image(systemName: item.symbol) }
          .buttonStyle(
            StatefulButtonStyle { label, state in
              label
                .font(.design(Typeface.barIcon))
                .foregroundStyle(state == .disabled ? DesignColor.disabled : .text)
                .frame(width: Metrics.tool.width - 0.5, height: Metrics.tool.height)
                .background { Capsule(style: .circular).fill(state.overlay) }
            }
          )
          .disabled(!item.isEnabled)
          .help(item.title)
          .accessibilityLabel(item.title)
      }
    }
    .background { PillShape() }
  }
}

/// A thin line between things in a bar.
struct BarSeparator: View {
  var color = DesignColor.separator
  @Environment(\.displayOptions) private var options

  var body: some View {
    Rectangle()
      .fill(options.increasesContrast ? DesignColor.strongEdge : color)
      .frame(width: 1, height: 14)
  }
}

/// The line where a bar ends.
struct BarEdge: View {
  @Environment(\.displayOptions) private var options

  var body: some View {
    Rectangle()
      .fill(options.increasesContrast ? DesignColor.strongEdge : .separator)
      .frame(height: 1)
  }
}
