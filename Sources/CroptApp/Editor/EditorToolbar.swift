import CroptCore
import SwiftUI

/// The bar above the image: the tools, how they draw, and the two buttons that finish the work.
///
/// It lies in the title bar. Its empty parts move the window.
struct EditorToolbar: View {
  /// The room for the buttons that close, minimise and enlarge the window.
  private static let windowButtons: CGFloat = 98

  let editor: Editor
  let view: EditorViewState
  let handlers: EditorHandlers

  var body: some View {
    HStack(spacing: Metrics.Space.medium) {
      IconPill(title: tooltip(of: .crop), symbol: EditorTool.crop.symbol, isChosen: isCropping) {
        editor.choose(isCropping ? .select : .crop)
      }
      if isCropping {
        CropOptions(editor: editor)
      } else {
        ToolCapsule(
          items: EditorTool.marking.map {
            .init(id: $0.id, title: tooltip(of: $0), symbol: $0.symbol)
          },
          chosen: editor.tool.id
        ) { id in
          if let tool = EditorTool.marking.first(where: { $0.id == id }) { editor.choose(tool) }
        }
        StyleSlots(editor: editor)
      }
      Spacer(minLength: 0)
      HStack(spacing: Metrics.Space.small) {
        ExportButton(
          title: "Save", doneTitle: "Saved", help: "Save the image (⌘S)",
          isRunning: editor.runningAction == .save, isDone: editor.isSaved
        ) { handlers.perform(.save, editor) }
        PillButton(title: "Done", help: "Close, and keep the changes (⌘↩)", isPrimary: true) {
          handlers.perform(.close, editor)
        }
      }
    }
    .padding(.leading, view.isFullScreen ? Metrics.barMargin : Self.windowButtons)
    .padding(.trailing, Metrics.barMargin)
    .frame(maxWidth: .infinity)
    .frame(height: Metrics.barHeight)
    .background { WindowHandle() }
    .background(DesignColor.bar)
    .overlay(alignment: .bottom) { BarEdge() }
    .followingDisplayOptions()
  }

  private var isCropping: Bool { editor.tool == .crop }

  private func tooltip(of tool: EditorTool) -> String {
    "\(tool.title) (\(tool.key.uppercased()))"
  }
}

/// Moves the window, as a title bar does.
private struct WindowHandle: NSViewRepresentable {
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
