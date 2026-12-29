import CroptCore
import SwiftUI

/// The bar below the image: the zoom, what was done last, and more ways out for the image.
struct EditorBottomBar: View {
  let editor: Editor
  let view: EditorViewState
  let handlers: EditorHandlers
  let undo: () -> Void
  let redo: () -> Void
  let zoom: (ZoomChange) -> Void
  /// Gives the display the window is on.
  let display: () -> Display?

  var body: some View {
    ZStack {
      HStack(spacing: Metrics.Space.small) {
        zoomSlot
        IconPillGroup(items: [
          .init(
            title: "Undo (⌘Z)", symbol: "arrow.uturn.backward", isEnabled: editor.canUndo,
            action: undo),
          .init(
            title: "Redo (⇧⌘Z)", symbol: "arrow.uturn.forward",
            isEnabled: view.canRedo(in: editor), action: redo),
        ])
        if editor.selectedAnnotation != nil {
          IconPillGroup(items: [
            .init(title: "Duplicate (⌘D)", symbol: "plus.square.on.square") {
              editor.duplicateSelection()
            },
            .init(title: "Delete (⌫)", symbol: "trash") { editor.deleteSelection() },
          ])
        }
        Spacer(minLength: 0)
        size.padding(.trailing, Metrics.Space.tiny)
        PinButton(pinCount: editor.pinCount) {
          if let display = display() { handlers.perform(.pin(on: display), editor) }
        }
        ExportButton(
          title: "Copy", doneTitle: "Copied", symbol: "doc.on.doc", help: "Copy the image (⌘C)",
          isRunning: editor.runningAction == .copy, isDone: editor.confirmed == .copy
        ) { handlers.perform(.copy, editor) }
      }
      DragOut(
        label: "Edited image. Drag it into another app.",
        handlers: DragOutHandlers(
          prepare: { handlers.prepareForDragging(editor) },
          fileForDragging: { handlers.fileForDragging(editor) },
          dragEnded: { handlers.dragEnded(editor, $0) },
          capture: editor.thumbnail))
    }
    .padding(.horizontal, Metrics.barMargin)
    .frame(maxWidth: .infinity)
    .frame(height: Metrics.barHeight)
    .background(DesignColor.bar)
    .overlay(alignment: .top) { BarEdge() }
    .followingDisplayOptions()
  }

  private var size: some View {
    let size = editor.content.crop.size
    return Text(verbatim: "\(Int(size.width)) × \(Int(size.height))")
      .font(.design(Typeface.secondary)).monospacedDigit()
      .foregroundStyle(DesignColor.textSecondary)
      .fixedSize()
      .help("Size of the image in pixels")
  }

  private var zoomSlot: some View {
    let percent = Double(view.zoom).formatted(
      .percent.precision(.fractionLength(view.zoom < 0.1 ? 1 : 0)))
    let steps: [CGFloat] = [0.5, 1, 2, 4]
    return Slot(
      title: "Zoom", value: percent, width: 78,
      menu: PopoverMenu(
        layout: .list(width: 150),
        options: [
          .init(title: "Fit in Window", isChosen: view.isFitted) { zoom(.fit) }
        ]
          + steps.map { step in
            .init(
              title: Double(step).formatted(.percent), isChosen: !view.isFitted && view.zoom == step
            ) { zoom(.exactly(step)) }
          })
    ) {
      Text(percent).monospacedDigit().lineLimit(1).fixedSize()
    }
  }
}

/// A button that makes an image. When that takes a while, it shows a spinner.
struct ExportButton: View {
  let title: String
  /// Takes the place of `title` while `isDone`, with a tick.
  let doneTitle: String
  var symbol: String?
  let help: String
  var isPrimary = false
  let isRunning: Bool
  /// Whether it just worked. See `Editor.confirmed`.
  let isDone: Bool
  let action: () -> Void
  @State private var isSlow = false

  var body: some View {
    PillButton(
      title: isDone ? doneTitle : title, help: help,
      symbol: isDone ? "checkmark" : symbol, symbolColor: isDone && !isPrimary ? .success : nil,
      isPrimary: isPrimary, isWorking: isSlow, action: action
    )
    .task(id: isRunning) {
      guard isRunning else { return isSlow = false }
      // A quick one would only flicker.
      if (try? await Task.sleep(for: .milliseconds(200))) != nil { isSlow = true }
    }
  }
}

/// Pins the image, and shows a tick for a moment.
private struct PinButton: View {
  let pinCount: Int
  let action: () -> Void
  @State private var showsDone = false

  var body: some View {
    IconPill(
      title: "Pin on the screen", symbol: showsDone ? "checkmark" : "pin",
      symbolColor: showsDone ? .success : nil, action: action
    )
    .task(id: pinCount) {
      guard pinCount > 0 else { return }
      showsDone = true
      if (try? await Task.sleep(for: .seconds(1.5))) != nil { showsDone = false }
    }
  }
}
