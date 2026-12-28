import SwiftUI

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
