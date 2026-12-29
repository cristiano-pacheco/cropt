import CroptCore
import SwiftUI

/// What an empty Board says: what it is for, and how to add images. It turns blue while the user
/// holds images over it.
struct BoardEmptyState: View {
  let board: Board
  let view: BoardViewState
  let perform: (BoardAction) -> Void

  var body: some View {
    VStack(spacing: 0) {
      Image(systemName: "photo.on.rectangle.angled")
        .font(.design(Typeface.emptyIcon))
        .foregroundStyle(view.isDropTarget ? DesignColor.accent : .textSecondary)
        .padding(.bottom, Metrics.Space.large)
        .accessibilityHidden(true)
      Text("Drop images here")
        .font(.design(Typeface.emptyTitle))
        .foregroundStyle(DesignColor.text)
        .padding(.bottom, Metrics.Space.tiny)
      Text("Put them side by side to tell a story. You can also paste one with ⌘V.")
        .font(.design(Typeface.body))
        .foregroundStyle(DesignColor.textSecondary)
        .padding(.bottom, Metrics.Space.huge)
      ExportButton(
        title: "Add Images…", doneTitle: "Add Images…", help: "Choose images to add (⌘O)",
        isPrimary: true, isRunning: board.arrivingImages > 0, isDone: false
      ) { perform(.add) }
    }
    .frame(width: 520, height: 280)
    .background { DropPlace(isTargeted: view.isDropTarget) }
    .followingDisplayOptions()
  }
}

/// The card with a dashed line that says where to drop.
private struct DropPlace: View {
  let isTargeted: Bool
  @Environment(\.displayOptions) private var options

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Metrics.dropRadius, style: .continuous)
    ZStack {
      shape.fill(isTargeted ? DesignColor.accentTint : .surface)
      shape.strokeBorder(edge, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
    }
  }

  private var edge: DesignColor {
    if isTargeted { return .accent }
    return options.increasesContrast ? .strongEdge : .fieldEdge
  }
}
