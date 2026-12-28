import SwiftUI

/// Everything on one tab: cards with a title above each.
struct SettingsPage<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Metrics.Space.huge) { content }
        .padding(Metrics.Space.huge)
        .frame(maxWidth: .infinity)
    }
    .font(.design(Typeface.body))
    .foregroundStyle(DesignColor.text)
    .tint(DesignColor.accent.color)
    .toggleStyle(RowToggleStyle())
    .labeledContentStyle(RowStyle())
  }
}

/// A white card. Each view in `content` is a row, with a line between two of them.
struct SettingsSection<Content: View>: View {
  private let title: String?
  private let content: Content
  @Environment(\.displayOptions) private var options

  init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Metrics.Space.small) {
      if let title {
        Text(title)
          .font(.design(Typeface.primaryPill))
          .padding(.leading, Metrics.Space.medium)
          .accessibilityAddTraits(.isHeader)
      }
      card
    }
  }

  private var card: some View {
    let shape = RoundedRectangle(cornerRadius: Metrics.popoverRadius, style: .circular)
    return Group(subviews: content) { rows in
      VStack(alignment: .leading, spacing: 0) {
        ForEach(rows) { row in
          if row.id != rows.first?.id { BarEdge().padding(.leading, Metrics.Space.medium) }
          row
            .padding(.horizontal, Metrics.Space.medium)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
        }
      }
    }
    .background { shape.fill(DesignColor.surface).elevation(.card) }
    .overlay {
      shape.strokeBorder(
        options.increasesContrast ? DesignColor.strongEdge : .pillEdge,
        lineWidth: options.increasesContrast ? 1 : 0.5
      )
      .allowsHitTesting(false)
    }
  }
}

/// The name at the left and the control at the right.
private struct RowStyle: LabeledContentStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: Metrics.Space.small) {
      configuration.label
      Spacer(minLength: Metrics.Space.medium)
      configuration.content
    }
  }
}

private struct RowToggleStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 0) {
      configuration.label.accessibilityHidden(true)
      Spacer(minLength: Metrics.Space.medium)
      Toggle(isOn: configuration.$isOn) { configuration.label }
        .toggleStyle(.switch)
        .labelsHidden()
        .controlSize(.small)
    }
  }
}

/// A pill that opens a menu of macOS, for a list that can be longer than the window. `items` are
/// the menu, usually a `Picker` in the style `inline`.
struct SettingsMenu<Items: View>: View {
  let title: String
  let value: String
  var symbol: String?
  @ViewBuilder let items: Items

  var body: some View {
    LabeledContent {
      Menu {
        items
      } label: {
        HStack(spacing: 6) {
          if let symbol {
            Image(systemName: symbol).font(.design(Typeface.barIcon)).accessibilityHidden(true)
          }
          Text(value)
          Image(systemName: "chevron.down")
            .font(.design(Typeface.chevron))
            .foregroundStyle(DesignColor.textSecondary)
            .accessibilityHidden(true)
        }
      }
      .menuStyle(.button)
      .menuIndicator(.hidden)
      .buttonStyle(PillButtonStyle())
      .fixedSize()
      .accessibilityLabel(title)
      .accessibilityValue(value)
    } label: {
      Text(title).accessibilityHidden(true)
    }
  }
}

/// A few choices beside each other, of which one is chosen.
struct SettingsChoice<Value: Hashable>: View {
  let title: String
  let options: [(value: Value, title: String)]
  @Binding var chosen: Value

  var body: some View {
    LabeledContent {
      HStack(spacing: 0) {
        ForEach(options, id: \.value) { option in
          let isChosen = option.value == chosen
          Button(option.title) { chosen = option.value }
            .buttonStyle(
              StatefulButtonStyle(isChosen: isChosen) { label, state in
                label
                  .font(.design(isChosen ? Typeface.primaryPill : Typeface.pill))
                  .foregroundStyle(isChosen ? DesignColor.onAccent : .text)
                  .padding(.horizontal, Metrics.Space.medium)
                  .frame(minWidth: 56)
                  .frame(height: Metrics.pillHeight)
                  .background { Capsule(style: .circular).fill(state.toolBackground) }
              }
            )
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
      }
      .background { Capsule(style: .circular).fill(DesignColor.group) }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(title)
    } label: {
      Text(title)
    }
  }
}

/// The look of `PillButton` for a button of SwiftUI with any label.
struct PillButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    StatefulButtonStyle { label, state in
      label
        .font(.design(Typeface.pill))
        .foregroundStyle(state == .disabled ? DesignColor.disabled : .text)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, Metrics.Space.medium)
        .frame(height: Metrics.pillHeight)
        .background { PillShape(state: state) }
    }
    .makeBody(configuration: configuration)
  }
}

/// A short explanation inside a section.
struct SettingsNote: View {
  private let text: String

  init(_ text: String) {
    self.text = text
  }

  var body: some View {
    Text(text)
      .font(.design(Typeface.secondary))
      .foregroundStyle(DesignColor.textSecondary)
      .lineSpacing(2)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.vertical, 2)
  }
}

/// Something that the user should do something about.
struct SettingsWarning: View {
  private let text: String

  init(_ text: String) {
    self.text = text
  }

  var body: some View {
    Label(text, systemImage: "exclamationmark.triangle.fill")
      .font(.design(Typeface.secondary))
      .foregroundStyle(DesignColor.danger)
      .fixedSize(horizontal: false, vertical: true)
  }
}
