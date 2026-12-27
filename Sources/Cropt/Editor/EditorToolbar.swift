import AppKit
import CroptCore
import SwiftUI

/// The two rows above the image. The first has the tools and what to do with the result. The second
/// has what can be changed about the tool or the selected Annotation, and the zoom.
///
/// The second row is always there, so the image does not jump when the user chooses another tool.
struct EditorToolbar: View {
  private static let toolRowHeight: CGFloat = 46
  private static let optionRowHeight: CGFloat = 38
  static let height = toolRowHeight + optionRowHeight

  let editor: Editor
  let view: EditorViewState
  let handlers: EditorHandlers
  let undo: () -> Void
  let redo: () -> Void
  let zoom: (ZoomChange) -> Void

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        tools
        Spacer(minLength: 0)
        HStack(spacing: 4) {
          IconButton("Undo (⌘Z)", symbol: "arrow.uturn.backward") { undo() }
            .disabled(!editor.canUndo)
          IconButton("Redo (⇧⌘Z)", symbol: "arrow.uturn.forward") { redo() }
            .disabled(!editor.canRedo && !view.canRedoTyping)
        }
        exportControls
      }
      .frame(height: Self.toolRowHeight)
      Rectangle().fill(Color(white: 0.9)).frame(height: 1)
      HStack(spacing: 14) {
        if editor.tool == .crop {
          CropOptions(editor: editor)
        } else {
          StyleOptions(editor: editor)
        }
        Spacer(minLength: 0)
        zoomControls
      }
      .frame(height: Self.optionRowHeight - 1)
    }
    .padding(.horizontal, 12)
    .frame(maxWidth: .infinity)
    .foregroundStyle(.black)
    .background(.white)
    .overlay(alignment: .bottom) { Rectangle().fill(Color(white: 0.8)).frame(height: 1) }
  }

  /// Every tool, with a line between the groups.
  private var tools: some View {
    HStack(spacing: 2) {
      ForEach(EditorTool.groups, id: \.first?.id) { group in
        if group != EditorTool.groups.first { ToolbarSeparator() }
        ForEach(group) { tool in
          IconButton(
            "\(tool.title) (\(tool.key.uppercased()))", symbol: tool.symbol,
            isChosen: editor.tool == tool
          ) { editor.choose(tool) }
        }
      }
    }
  }

  private var zoomControls: some View {
    HStack(spacing: 4) {
      IconButton("Zoom out (⌘−)", symbol: "minus.magnifyingglass") { zoom(.smaller) }
      Menu {
        Button("Fit in Window") { zoom(.fit) }
        Button("50%") { zoom(.exactly(0.5)) }
        Button("100%") { zoom(.exactly(1)) }
        Button("200%") { zoom(.exactly(2)) }
      } label: {
        Text(view.zoom, format: .percent.precision(.fractionLength(view.zoom < 0.1 ? 1 : 0)))
          .monospacedDigit()
      }
      .frame(width: 72)
      .help("Zoom")
      IconButton("Zoom in (⌘+)", symbol: "plus.magnifyingglass") { zoom(.larger) }
    }
  }

  private var exportControls: some View {
    HStack(spacing: 8) {
      DragOut(editor: editor, handlers: handlers)
        .frame(width: 32, height: 26)
        .background(RoundedRectangle(cornerRadius: 6).stroke(Color(white: 0.6)))
        .onHover { if $0 { handlers.prepareForDragging(editor) } }
      Button("Copy") { handlers.perform(.copy, editor) }
        .help("Copy the image (⌘C)")
      Button(editor.isSaved ? "Saved" : "Save") { handlers.perform(.save, editor) }
        .help("Save the image (⌘S)")
    }
    .fixedSize()
  }
}

/// The handle that drags the edited image into another app.
private struct DragOut: NSViewRepresentable {
  let editor: Editor
  let handlers: EditorHandlers

  func makeNSView(context: Context) -> DraggableImage {
    let icon = NSImage(systemSymbolName: "photo", accessibilityDescription: nil) ?? NSImage()
    let view = DraggableImage(
      icon, label: "Edited image. Drag it into another app.",
      fileForDragging: { handlers.fileForDragging(editor) },
      fileWasDropped: { handlers.fileWasDropped(editor) })
    view.contentTintColor = .black
    view.toolTip = "Drag the image into another app"
    return view
  }

  func updateNSView(_ view: DraggableImage, context: Context) {}
}
