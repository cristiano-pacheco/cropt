import SwiftUI

/// What a control looks like at one moment.
enum ControlState: CaseIterable {
  case normal, hover, pressed, chosen, focused, disabled

  /// The first that applies, from the most to the least important. The keyboard focus is a ring
  /// beside any of them.
  init(isEnabled: Bool, isChosen: Bool, isPressed: Bool, isHovered: Bool) {
    if !isEnabled {
      self = .disabled
    } else if isChosen {
      self = .chosen
    } else if isPressed {
      self = .pressed
    } else {
      self = isHovered ? .hover : .normal
    }
  }

  /// What lies over a white pill or row.
  var overlay: DesignColor {
    switch self {
    case .hover: .hover
    case .pressed, .chosen: .pressed
    case .normal, .focused, .disabled: .none
    }
  }

  /// What lies over a tool, on the grey of its capsule.
  var toolBackground: DesignColor {
    switch self {
    case .hover: .toolHover
    case .pressed: .toolPressed
    case .chosen: .accent
    case .normal, .focused, .disabled: .none
    }
  }

  /// The colour of the main button.
  var primaryBackground: DesignColor {
    switch self {
    case .hover: .accentHover
    case .pressed, .chosen: .accentPressed
    case .disabled: .accentDisabled
    case .normal, .focused: .accent
    }
  }
}

extension EnvironmentValues {
  /// Draws every control inside in one state, for the picture of all states.
  var shownState: ControlState? {
    get { self[ShownStateKey.self] }
    set { self[ShownStateKey.self] = newValue }
  }
}

private struct ShownStateKey: EnvironmentKey {
  static let defaultValue: ControlState? = nil
}

/// A button style that knows all of a button's states. `content` draws the label in one of them.
struct StatefulButtonStyle<Content: View>: ButtonStyle {
  var isChosen = false
  /// The corners of the ring that shows the keyboard focus, or `nil` for a capsule.
  var ringRadius: CGFloat?
  @ViewBuilder let content: (ButtonStyleConfiguration.Label, ControlState) -> Content

  func makeBody(configuration: Configuration) -> some View {
    StatefulLabel(isPressed: configuration.isPressed, isChosen: isChosen, ringRadius: ringRadius) {
      content(configuration.label, $0)
    }
  }
}

private struct StatefulLabel<Content: View>: View {
  let isPressed: Bool
  let isChosen: Bool
  let ringRadius: CGFloat?
  @ViewBuilder let content: (ControlState) -> Content

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.isFocused) private var isFocused
  @Environment(\.shownState) private var shownState
  @State private var isHovered = false

  var body: some View {
    let state =
      shownState
      ?? ControlState(
        isEnabled: isEnabled, isChosen: isChosen, isPressed: isPressed, isHovered: isHovered)
    content(state)
      .contentShape(Rectangle())
      .onHover { isHovered = $0 }
      .overlay { if (isFocused && isEnabled) || shownState == .focused { ring } }
      .focusEffectDisabled()
  }

  /// 2 points outside of the control.
  private var ring: some View {
    let width = Metrics.focusRing
    return RoundedRectangle(
      cornerRadius: (ringRadius ?? Metrics.pillHeight / 2) + 1.5 * width, style: .circular
    )
    .stroke(DesignColor.accent, lineWidth: width)
    .padding(-1.5 * width)
    .allowsHitTesting(false)
  }
}
