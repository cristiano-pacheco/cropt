import SwiftUI

/// A pill that shows what is chosen now, and offers the rest in a popover.
struct Slot<Current: View>: View {
  /// What it changes, such as "Colour".
  let title: String
  /// What is chosen now, for VoiceOver.
  let value: String
  var width = Metrics.slotWidth
  let menu: PopoverMenu
  @ViewBuilder let current: Current
  @State private var isOpen = false

  var body: some View {
    Button {
      isOpen = true
    } label: {
      current
    }
    .buttonStyle(
      StatefulButtonStyle { label, state in
        HStack(spacing: 0) {
          label.frame(maxWidth: .infinity)
          Image(systemName: "chevron.down")
            .font(.design(Typeface.chevron))
            .foregroundStyle(state == .disabled ? DesignColor.disabled : .textSecondary)
            .frame(width: 12)
        }
        .font(.design(Typeface.pill))
        .foregroundStyle(state == .disabled ? DesignColor.disabled : .text)
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .frame(width: width, height: Metrics.pillHeight)
        .background { PillShape(state: isOpen ? .chosen : state) }
      }
    )
    .popoverMenu(menu, isOpen: $isOpen)
    .help(title)
    .accessibilityLabel(title)
    .accessibilityValue(value)
  }
}
