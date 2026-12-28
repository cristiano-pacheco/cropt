import AppKit
import CroptCore
import SwiftUI

/// The handle that drags the edited image into another app.
struct DragOut: NSViewRepresentable {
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
