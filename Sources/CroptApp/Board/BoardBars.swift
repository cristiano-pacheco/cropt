import CroptCore
import SwiftUI

/// The bar above the page. It lies in the title bar, and its empty parts move the window.
struct BoardTopBar: View {
  let board: Board
  let view: BoardViewState
  let perform: (BoardAction) -> Void

  var body: some View {
    HStack(spacing: Metrics.Space.medium) {
      Spacer(minLength: 0)
      // An empty Board has this button in its middle.
      if !board.content.images.isEmpty {
        ExportButton(
          title: "Add Images", doneTitle: "Add Images", symbol: "plus",
          help: "Choose images to add (⌘O)", isRunning: board.arrivingImages > 0, isDone: false
        ) { perform(.add) }
      }
    }
    .padding(.leading, view.isFullScreen ? Metrics.barMargin : Metrics.windowButtons)
    .padding(.trailing, Metrics.barMargin)
    .frame(maxWidth: .infinity)
    .frame(height: Metrics.barHeight)
    .background { WindowHandle() }
    .background(DesignColor.bar)
    .overlay(alignment: .bottom) { BarEdge() }
    .followingDisplayOptions()
  }
}

/// The bar below the page: the zoom, and the ways out for the finished image.
struct BoardBottomBar: View {
  let board: Board
  let view: BoardViewState
  let zoom: (ZoomChange) -> Void
  let perform: (BoardAction) -> Void

  var body: some View {
    HStack(spacing: Metrics.Space.small) {
      if !board.content.images.isEmpty {
        ZoomSlot(zoom: view.zoom, isFitted: view.isFitted, change: zoom)
      }
      Spacer(minLength: 0)
      if !board.content.images.isEmpty {
        ExportButton(
          title: "Save", doneTitle: "Saved", help: "Save the Board as one image (⌘S)",
          isRunning: board.runningAction == .save, isDone: board.confirmed == .save
        ) { perform(.save) }
        ExportButton(
          title: "Copy", doneTitle: "Copied", symbol: "doc.on.doc",
          help: "Copy the Board as one image (⌘C)", isPrimary: true,
          isRunning: board.runningAction == .copy, isDone: board.confirmed == .copy
        ) { perform(.copy) }
      }
    }
    .padding(.horizontal, Metrics.barMargin)
    .frame(maxWidth: .infinity)
    .frame(height: Metrics.barHeight)
    .background(DesignColor.bar)
    .overlay(alignment: .top) { BarEdge() }
    .followingDisplayOptions()
  }
}
