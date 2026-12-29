import SwiftUI

/// A row of icons on grey, of which one is chosen. An icon can have its name beside it.
struct ToolCapsule<ID: Hashable>: View {
  struct Item: Identifiable {
    let id: ID
    let title: String
    let symbol: String
    /// The tooltip, when `title` alone would not explain it. The button then also shows `title`.
    var help: String?
  }

  let items: [Item]
  let chosen: ID?
  let choose: (ID) -> Void
  @FocusState private var focused: ID?

  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
        Button {
          choose(item.id)
        } label: {
          HStack(spacing: 5) {
            ToolIcon(symbol: item.symbol)
            if item.help != nil { Text(item.title).font(.design(Typeface.pill)).fixedSize() }
          }
        }
        .buttonStyle(
          StatefulButtonStyle(isChosen: item.id == chosen) { label, state in
            label
              .foregroundStyle(
                state == .chosen
                  ? DesignColor.onAccent : state == .disabled ? .disabled : .text
              )
              .padding(.horizontal, item.help == nil ? 0 : Metrics.Space.medium)
              .frame(width: item.help == nil ? Metrics.tool.width : nil)
              .frame(height: Metrics.tool.height)
              .background { Capsule(style: .circular).fill(state.toolBackground) }
          }
        )
        .focused($focused, equals: item.id)
        .overlay(alignment: .leading) {
          if hasSeparator(before: index) {
            BarSeparator(color: .groupSeparator).offset(x: -0.5).allowsHitTesting(false)
          }
        }
        .help(item.help ?? item.title)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(item.id == chosen ? .isSelected : [])
      }
    }
    .background { Capsule(style: .circular).fill(DesignColor.group) }
    .onMoveCommand { direction in move(direction) }
  }

  /// Not beside the chosen one, which stands out by itself.
  private func hasSeparator(before index: Int) -> Bool {
    index > 0 && items[index].id != chosen && items[index - 1].id != chosen
  }

  private func move(_ direction: MoveCommandDirection) {
    let step = direction == .left ? -1 : direction == .right ? 1 : 0
    guard step != 0, let index = items.firstIndex(where: { $0.id == focused }),
      items.indices.contains(index + step)
    else { return }
    focused = items[index + step].id
  }
}

/// An icon of the bars.
private struct ToolIcon: View {
  let symbol: String

  var body: some View {
    Image(systemName: symbol).font(.design(Typeface.barIcon))
  }
}
