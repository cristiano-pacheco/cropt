import CroptCore
import SwiftUI

/// Shows how large the window shows things, and offers other sizes.
struct ZoomSlot: View {
  let zoom: CGFloat
  /// Whether the zoom follows the size of the window.
  let isFitted: Bool
  let change: (ZoomChange) -> Void

  var body: some View {
    let percent = Double(zoom).formatted(
      .percent.precision(.fractionLength(zoom < 0.1 ? 1 : 0)))
    let steps: [CGFloat] = [0.5, 1, 2, 4]
    Slot(
      title: "Zoom", value: percent, width: 78,
      menu: PopoverMenu(
        layout: .list(width: 150),
        options: [
          .init(title: "Fit in Window", isChosen: isFitted) { change(.fit) }
        ]
          + steps.map { step in
            .init(title: Double(step).formatted(.percent), isChosen: !isFitted && zoom == step) {
              change(.exactly(step))
            }
          })
    ) {
      Text(percent).monospacedDigit().lineLimit(1).fixedSize()
    }
  }
}
