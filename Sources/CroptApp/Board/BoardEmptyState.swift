import CroptCore
import SwiftUI

/// What an empty Board says: what it is for, and how to add images.
struct BoardEmptyState: View {
  let board: Board
  let perform: (BoardAction) -> Void

  var body: some View {
    VStack(spacing: 0) {
      Image(systemName: "photo.on.rectangle.angled")
        .font(.design(Typeface.emptyIcon))
        .foregroundStyle(DesignColor.textSecondary)
        .padding(.bottom, Metrics.Space.large)
        .accessibilityHidden(true)
      Text("Tell a story with several images")
        .font(.design(Typeface.emptyTitle))
        .foregroundStyle(DesignColor.text)
        .padding(.bottom, Metrics.Space.tiny)
      Text("Choose images from your Mac. Cropt puts them side by side in one picture.")
        .font(.design(Typeface.body))
        .foregroundStyle(DesignColor.textSecondary)
        .padding(.bottom, Metrics.Space.huge)
      ExportButton(
        title: "Add Images…", doneTitle: "Add Images…", help: "Choose images to add (⌘O)",
        isPrimary: true, isRunning: board.arrivingImages > 0, isDone: false
      ) { perform(.add) }
    }
    .frame(width: 520, height: 280)
    .followingDisplayOptions()
  }
}
