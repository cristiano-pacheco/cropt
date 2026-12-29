import AppKit
import CroptCore
import SwiftUI

/// The handle that drags the edited image into another app.
struct DragOut: View {
  let editor: Editor
  let handlers: EditorHandlers
  @State private var isHovered = false

  var body: some View {
    HStack(spacing: Metrics.Space.medium + 2) {
      grip
      Text("Drag out").font(.design(Typeface.pill)).foregroundStyle(DesignColor.text)
      grip
    }
    .frame(width: 132, height: 30)
    .background { PillShape(state: isHovered ? .hover : .normal) }
    .accessibilityHidden(true)
    .overlay { DragSource(editor: editor, handlers: handlers) }
    .onHover {
      isHovered = $0
      if $0 { handlers.prepareForDragging(editor) }
    }
  }

  private var grip: some View {
    Image(systemName: "line.3.horizontal")
      .font(.system(size: 10, weight: .medium))
      .foregroundStyle(DesignColor.textSecondary)
  }
}

/// Lies over the pill and takes the pointer.
private struct DragSource: NSViewRepresentable {
  let editor: Editor
  let handlers: EditorHandlers

  func makeNSView(context: Context) -> DraggableImage {
    let icon = NSImage(systemSymbolName: "photo", accessibilityDescription: nil) ?? NSImage()
    let view = DraggableImage(
      icon, label: "Edited image. Drag it into another app.", isVisible: false,
      fileForDragging: { handlers.fileForDragging(editor) },
      dragEnded: { handlers.dragEnded(editor, $0) })
    view.capture = editor.thumbnail
    view.toolTip = "Drag the image into another app"
    return view
  }

  func updateNSView(_ view: DraggableImage, context: Context) {}
}
