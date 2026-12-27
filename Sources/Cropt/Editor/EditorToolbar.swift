import AppKit
import CroptCore
import SwiftUI

/// The row above the image: tools on the left, and what to do with the result on the right.
struct EditorToolbar: View {
  static let height: CGFloat = 48

  let editor: Editor
  let view: EditorViewState
  let handlers: EditorHandlers
  let zoom: (ZoomChange) -> Void

  var body: some View {
    HStack(spacing: 14) {
      HStack(spacing: 4) {
        ForEach(EditorTool.all) { tool in
          ToolButton(tool: tool, isChosen: editor.tool == tool) { editor.choose(tool) }
        }
      }
      if editor.tool == .crop { cropOptions }
      Spacer(minLength: 0)
      HStack(spacing: 4) {
        IconButton("Undo (⌘Z)", symbol: "arrow.uturn.backward") { editor.undo() }
          .disabled(!editor.canUndo)
        IconButton("Redo (⇧⌘Z)", symbol: "arrow.uturn.forward") { editor.redo() }
          .disabled(!editor.canRedo)
      }
      zoomControls
      exportControls
    }
    .padding(.horizontal, 12)
    .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height)
    .foregroundStyle(.black)
    .background(.white)
    .overlay(alignment: .bottom) { Rectangle().fill(Color(white: 0.8)).frame(height: 1) }
  }

  private var cropOptions: some View {
    HStack(spacing: 8) {
      Picker(
        "Proportions",
        selection: Binding(
          get: { editor.content.cropRatio }, set: { editor.chooseCropRatio($0) })
      ) {
        ForEach(CropRatio.allCases) { Text($0.title).tag($0) }
      }
      .labelsHidden()
      .fixedSize()
      .help("Proportions of the crop")
      Text(verbatim: "\(Int(editor.content.crop.width)) × \(Int(editor.content.crop.height))")
        .monospacedDigit()
        .fixedSize()
        .accessibilityLabel("Size of the crop in pixels")
      Button("Reset") { editor.resetCrop() }
        .help("Show the whole image again")
        .disabled(editor.content.crop == editor.renderer.imageBounds)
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

/// Chooses a tool, and shows whether it is the one in use.
private struct ToolButton: View {
  let tool: EditorTool
  let isChosen: Bool
  let choose: () -> Void

  var body: some View {
    IconButton("\(tool.title) (\(tool.key.uppercased()))", symbol: tool.symbol, action: choose)
      .background(
        isChosen ? Color(white: 0.85) : .clear, in: RoundedRectangle(cornerRadius: 6)
      )
      .accessibilityAddTraits(isChosen ? .isSelected : [])
  }
}

/// A button with only an icon. `title` is its tooltip, and VoiceOver says it.
private struct IconButton: View {
  @Environment(\.isEnabled) private var isEnabled
  private let title: String
  private let symbol: String
  private let action: () -> Void

  init(_ title: String, symbol: String, action: @escaping () -> Void) {
    self.title = title
    self.symbol = symbol
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 15))
        .foregroundStyle(isEnabled ? .black : Color(white: 0.7))
        .frame(width: 30, height: 28)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(title)
    .accessibilityLabel(title)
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
