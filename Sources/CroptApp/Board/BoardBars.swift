import CroptCore
import SwiftUI

/// The bar above the page. It lies in the title bar, and its empty parts move the window.
struct BoardTopBar: View {
  let board: Board
  let view: BoardViewState
  let perform: (BoardAction) -> Void
  /// Gives the keyboard back to the Board. A size of the crop that is still being typed counts then.
  let focusCanvas: () -> Void
  /// A narrower bar has no room beside all the tools for the whole name of the button.
  private static let widthForWords: CGFloat = 1130
  @State private var width: CGFloat = 0

  var body: some View {
    HStack(spacing: Metrics.Space.medium) {
      if !board.summary.isEmpty {
        // It works on one image. The Board itself has no crop.
        IconPill(
          title: EditorTool.crop.tooltip, symbol: EditorTool.crop.symbol,
          isChosen: board.crop != nil
        ) {
          guard board.crop != nil else { return board.startCrop() }
          focusCanvas()
          board.applyCrop()
        }
        .disabled(board.crop == nil && !board.summary.canCrop)
      }
      if let crop = board.crop {
        Spacer(minLength: 0)
        CropControls(editing: crop, focusImage: focusCanvas)
        Spacer(minLength: 0)
        CropFinish(editing: crop, focusImage: focusCanvas)
      } else {
        // Every Annotation belongs to an image, so an empty Board has nothing to draw on.
        if !board.summary.isEmpty {
          MarkingTools(tools: BoardTools.all, editing: board.tools)
          StyleSlots(editing: board.tools)
        }
        // In a tidy layout nothing overlaps, so images have no order to change.
        if board.summary.canStack {
          IconPillGroup(items: [
            .init(
              title: "Bring to Front (])", symbol: "square.3.layers.3d.top.filled",
              isEnabled: !board.summary.isSelectionInFront, action: board.bringSelectionToFront),
            .init(
              title: "Send to Back ([)", symbol: "square.3.layers.3d.bottom.filled",
              isEnabled: !board.summary.isSelectionAtBack, action: board.sendSelectionToBack),
          ])
        }
        Spacer(minLength: 0)
        // An empty Board has this button in its middle.
        if !board.summary.isEmpty {
          BoardBackgroundSlot(board: board)
          PillButton(
            title: "Clear", help: "Take everything off the Board. Undo brings it back.",
            action: board.clear)
          ExportButton(
            title: width < Self.widthForWords ? "Add" : "Add Images",
            doneTitle: width < Self.widthForWords ? "Add" : "Add Images",
            symbol: "plus",
            help: "Choose images to add (⌘O)", isRunning: board.arrivingImages > 0, isDone: false
          ) { perform(.add) }
          .accessibilityLabel("Add Images")
        }
      }
    }
    .padding(.leading, view.isFullScreen ? Metrics.barMargin : Metrics.windowButtons)
    .padding(.trailing, Metrics.barMargin)
    .frame(maxWidth: .infinity)
    .frame(height: Metrics.barHeight)
    .background { WindowHandle() }
    .background(DesignColor.bar)
    .overlay(alignment: .bottom) { BarEdge() }
    .onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: {
      width = $0
    }
    .noticingThePointer()
    .followingDisplayOptions()
  }
}

/// The bar below the page: the zoom, what was done last, how the images lie, and the ways out for the
/// finished image.
struct BoardBottomBar: View {
  let board: Board
  let view: BoardViewState
  let undo: () -> Void
  let redo: () -> Void
  let zoom: (ZoomChange) -> Void
  let dragOut: DragOutHandlers
  let perform: (BoardAction) -> Void
  /// A narrower bar has no room between the picker in its middle and Save for the words "Drag out".
  private static let widthForWords: CGFloat = 1070
  @State private var width: CGFloat = 0

  var body: some View {
    ZStack {
      HStack(spacing: Metrics.Space.small) {
        if !board.summary.isEmpty {
          ZoomSlot(zoom: view.zoom, isFitted: view.isFitted, change: zoom)
        }
        IconPillGroup(items: [
          .init(
            title: "Undo (⌘Z)", symbol: "arrow.uturn.backward", isEnabled: board.canUndo,
            action: undo),
          .init(
            title: "Redo (⇧⌘Z)", symbol: "arrow.uturn.forward",
            isEnabled: view.canRedo(on: board), action: redo),
        ])
        if board.summary.hasSelection, board.crop == nil {
          IconPill(title: "Delete (⌫)", symbol: "trash", action: board.deleteSelection)
        }
        Spacer(minLength: 0)
        if !board.summary.isEmpty {
          DragOut(
            label: "Board as one image. Drag it into another app.", handlers: dragOut,
            isCompact: width < Self.widthForWords)
          ExportButton(
            title: "Save", doneTitle: "Saved", help: "Save the Board as one image (⌘S)",
            isRunning: board.runningAction == .save, isDone: board.confirmed == .save
          ) { perform(.save) }
          // During a crop the blue button is Apply, as in the Editor.
          ExportButton(
            title: "Copy", doneTitle: "Copied", symbol: "doc.on.doc",
            help: "Copy the Board as one image (⌘C)", isPrimary: board.crop == nil,
            isRunning: board.runningAction == .copy, isDone: board.confirmed == .copy
          ) { perform(.copy) }
        }
      }
      if !board.summary.isEmpty { BoardLayoutPicker(board: board) }
    }
    .padding(.horizontal, Metrics.barMargin)
    .frame(maxWidth: .infinity)
    .frame(height: Metrics.barHeight)
    .background(DesignColor.bar)
    .overlay(alignment: .top) { BarEdge() }
    .onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: {
      width = $0
    }
    .followingDisplayOptions()
  }
}

extension View {
  /// For a bar that has no control at first. SwiftUI decides once for each window part whether it
  /// follows the pointer. Without this, controls that appear later never know that the pointer is
  /// over them.
  fileprivate func noticingThePointer() -> some View {
    onHover { _ in }
  }
}
