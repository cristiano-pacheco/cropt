import SwiftUI

extension View {
  /// The look of a text field with a number, 72 points wide in the crop controls.
  func designField(isWrong: Bool = false, isFocused: Bool = false) -> some View {
    modifier(DesignField(isWrong: isWrong, isFocused: isFocused))
  }
}

private struct DesignField: ViewModifier {
  let isWrong: Bool
  let isFocused: Bool
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.shownState) private var shownState
  @Environment(\.displayOptions) private var options
  @State private var isHovered = false

  func body(content: Content) -> some View {
    let isDisabled = !isEnabled || shownState == .disabled
    let shape = RoundedRectangle(cornerRadius: Metrics.fieldRadius, style: .circular)
    content
      .textFieldStyle(.plain)
      .font(.design(NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)))
      .foregroundStyle(isDisabled ? DesignColor.disabled : .text)
      .multilineTextAlignment(.trailing)
      .padding(.horizontal, 10)
      .frame(height: Metrics.pillHeight)
      .background { shape.fill(isDisabled ? DesignColor.canvas : .surface) }
      .overlay { shape.strokeBorder(edge, lineWidth: isWrong ? 1.5 : 1).allowsHitTesting(false) }
      .overlay {
        if isFocused || shownState == .focused {
          RoundedRectangle(cornerRadius: Metrics.fieldRadius + 3, style: .circular)
            .stroke(DesignColor.accent, lineWidth: Metrics.focusRing)
            .padding(-3)
            .allowsHitTesting(false)
        }
      }
      .onHover { isHovered = $0 }
      .focusEffectDisabled()
  }

  private var edge: DesignColor {
    if isWrong { return .danger }
    if options.increasesContrast { return .strongEdge }
    return isHovered || shownState == .hover ? .fieldEdgeHover : .fieldEdge
  }
}
