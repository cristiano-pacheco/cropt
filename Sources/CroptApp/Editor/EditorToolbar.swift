import CroptCore
import SwiftUI

/// The bar above the image: the tools, how they draw, and the two buttons that finish the work.
///
/// It lies in the title bar. Its empty parts move the window.
struct EditorToolbar: View {
  let editor: Editor
  let view: EditorViewState
  let handlers: EditorHandlers
  /// Gives the keyboard back to the image.
  let focusImage: () -> Void

  var body: some View {
    HStack(spacing: Metrics.Space.medium) {
      IconPill(
        title: EditorTool.crop.tooltip, symbol: EditorTool.crop.symbol, isChosen: editor.isCropping
      ) {
        guard editor.isCropping else { return editor.choose(.crop) }
        // As Apply does: the tool from before comes back.
        focusImage()
        editor.applyCrop()
      }
      if editor.isCropping {
        Spacer(minLength: 0)
        CropControls(editor: editor, focusImage: focusImage)
        Spacer(minLength: 0)
        CropFinish(editor: editor, focusImage: focusImage)
      } else {
        MarkingTools(tools: EditorTool.marking, editing: editor)
        StyleSlots(editor: editor)
        Spacer(minLength: 0)
        finish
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

  private var finish: some View {
    HStack(spacing: Metrics.Space.small) {
      ExportButton(
        title: "Save", doneTitle: "Saved", help: "Save the image (⌘S)",
        isRunning: editor.runningAction == .save, isDone: editor.confirmed == .save
      ) { handlers.perform(.save, editor) }
      PillButton(title: "Done", help: "Close, and keep the changes (⌘↩)", isPrimary: true) {
        handlers.perform(.close, editor)
      }
    }
  }
}

/// The tools that draw, in an Editor and on the Board.
struct MarkingTools: View {
  let tools: [EditorTool]
  let editing: ImageEditing

  var body: some View {
    ToolCapsule(
      items: tools.map { .init(id: $0.id, title: $0.tooltip, symbol: $0.symbol) },
      chosen: editing.tool.id
    ) { id in
      if let tool = tools.first(where: { $0.id == id }) { editing.choose(tool) }
    }
  }
}

extension EditorTool {
  /// Its name and its key.
  fileprivate var tooltip: String { "\(title) (\(key.uppercased()))" }
}

/// Moves the window, as a title bar does.
struct WindowHandle: NSViewRepresentable {
  func makeNSView(context: Context) -> NSView { HandleView() }
  func updateNSView(_ view: NSView, context: Context) {}

  private final class HandleView: NSView {
    override func mouseDown(with event: NSEvent) {
      guard let window = unsafe window else { return }
      guard event.clickCount == 2 else { return window.performDrag(with: event) }
      // What the user chose for the title bars of all apps.
      switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
      case "None": break
      case "Minimize": window.performMiniaturize(nil)
      default: window.performZoom(nil)
      }
    }
  }
}
