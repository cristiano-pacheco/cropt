import SwiftUI

/// Which tab of the settings is open.
@MainActor
@Observable
final class SettingsTabs {
  let all: [SettingsTab]
  private(set) var openTitle: String?
  /// Called when the user opens another tab.
  @ObservationIgnored var opened: (SettingsTab) -> Void = { _ in }

  init(all: [SettingsTab]) {
    self.all = all
    openTitle = all.first?.title
  }

  var open: SettingsTab? { all.first { $0.title == openTitle } }

  func open(_ tab: SettingsTab) {
    openTitle = tab.title
    opened(tab)
  }
}

/// Everything in the settings window.
struct SettingsView: View {
  let tabs: SettingsTabs
  let height: SettingsHeight

  var body: some View {
    VStack(spacing: 0) {
      SettingsTabBar(tabs: tabs)
      if let tab = tabs.open {
        tab.content
          // Another tab begins at its top.
          .id(tab.title)
          .modifier(HeightLimited(height: height))
          .background(DesignColor.canvas)
      }
    }
    .frame(width: 540)
    .followingDisplayOptions()
  }
}

/// The names of the tabs, each under its icon.
struct SettingsTabBar: View {
  /// With the line below it.
  static let height: CGFloat = 65

  let tabs: SettingsTabs
  @FocusState private var focused: String?

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 2) {
        ForEach(tabs.all, id: \.title) { tab in button(for: tab) }
      }
      .frame(maxWidth: .infinity)
      .frame(height: Self.height - 1, alignment: .top)
      .onMoveCommand(perform: move)
      BarEdge()
    }
    .background(DesignColor.bar)
  }

  private func button(for tab: SettingsTab) -> some View {
    let isOpen = tab.title == tabs.openTitle
    return Button {
      tabs.open(tab)
    } label: {
      VStack(spacing: 3) {
        Image(systemName: tab.symbol)
          .font(.system(size: 17, weight: .medium))
          .frame(height: 22)
        Text(tab.title).font(.system(size: 11, weight: isOpen ? .semibold : .medium))
      }
    }
    .buttonStyle(
      StatefulButtonStyle(isChosen: isOpen, ringRadius: Metrics.rowRadius) { label, state in
        label
          .foregroundStyle(isOpen ? DesignColor.accentHover : .text)
          .lineLimit(1)
          .fixedSize()
          .padding(.horizontal, 7)
          .frame(minWidth: 58)
          .frame(height: 52)
          .background {
            RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .circular)
              .fill(isOpen ? DesignColor.accentTint : state.overlay)
          }
      }
    )
    .focused($focused, equals: tab.title)
    .accessibilityLabel(tab.title)
    .accessibilityAddTraits(isOpen ? .isSelected : [])
  }

  private func move(_ direction: MoveCommandDirection) {
    let step = direction == .left ? -1 : direction == .right ? 1 : 0
    guard step != 0, let index = tabs.all.firstIndex(where: { $0.title == focused }),
      tabs.all.indices.contains(index + step)
    else { return }
    focused = tabs.all[index + step].title
  }
}
