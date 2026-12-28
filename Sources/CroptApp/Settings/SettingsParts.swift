import AppKit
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
    // A click on the name works too.
    .contentShape(Rectangle())
    .onTapGesture { configuration.isOn.toggle() }
  }
}

/// A pill that opens a menu of macOS, for a list that can be longer than the window.
struct SettingsMenu<Value: Hashable>: View {
  struct Option {
    let value: Value
    let title: String
    var symbol: String?
  }

  let title: String
  /// A line lies between two groups.
  let groups: [[Option]]
  @Binding var chosen: Value
  @State private var anchor = NSView()

  var body: some View {
    let option = groups.joined().first { $0.value == chosen }
    LabeledContent {
      Button(action: open) {
        HStack(spacing: 6) {
          if let symbol = option?.symbol {
            Image(systemName: symbol).font(.design(Typeface.barIcon))
          }
          Text(option?.title ?? "")
          Image(systemName: "chevron.down")
            .font(.design(Typeface.chevron))
            .foregroundStyle(DesignColor.textSecondary)
        }
      }
      .buttonStyle(PillButtonStyle())
      .background { MenuAnchor(view: anchor).accessibilityHidden(true) }
      .accessibilityLabel(title)
      .accessibilityValue(option?.title ?? "")
    } label: {
      Text(title).accessibilityHidden(true)
    }
  }

  private func open() {
    let menu = NSMenu()
    menu.appearance = NSAppearance(named: .aqua)
    for (index, group) in groups.enumerated() {
      if index > 0 { menu.addItem(.separator()) }
      for option in group {
        let item = ActionItem(option.title) { chosen = option.value }
        item.image = option.symbol.flatMap {
          NSImage(systemSymbolName: $0, accessibilityDescription: nil)
        }
        item.state = option.value == chosen ? .on : .off
        menu.addItem(item)
      }
    }
    // Under the pill.
    let bottom = anchor.isFlipped ? anchor.bounds.maxY + 4 : anchor.bounds.minY - 4
    menu.popUp(positioning: nil, at: CGPoint(x: anchor.bounds.minX, y: bottom), in: anchor)
  }
}

/// Where a menu opens.
private struct MenuAnchor: NSViewRepresentable {
  let view: NSView

  func makeNSView(context: Context) -> NSView { view }
  func updateNSView(_ view: NSView, context: Context) {}
}

private final class ActionItem: NSMenuItem {
  private let choose: () -> Void

  init(_ title: String, choose: @escaping () -> Void) {
    self.choose = choose
    super.init(title: title, action: #selector(chosen), keyEquivalent: "")
    target = self
  }

  @available(*, unavailable)
  required init(coder: NSCoder) {
    fatalError("ActionItem is only created in code")
  }

  @objc private func chosen() { choose() }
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
