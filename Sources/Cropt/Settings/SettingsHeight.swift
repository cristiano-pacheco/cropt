import SwiftUI

/// How tall a settings tab may be. A taller one scrolls.
@MainActor
@Observable
final class SettingsHeight {
  var limit = CGFloat.infinity
}

/// Makes a form as tall as its content, up to the limit. From there on, the form scrolls.
struct HeightLimited: ViewModifier {
  let height: SettingsHeight

  func body(content: Content) -> some View {
    AtMost(height: height.limit) { content }
      .scrollBounceBehavior(.basedOnSize)
      .scrollIndicatorsFlash(onAppear: true)
  }
}

/// Gives its only view the height it wants, up to `height`.
private struct AtMost: Layout {
  let height: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let wanted =
      subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
    return CGSize(width: wanted.width, height: min(wanted.height, height))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
  }
}
