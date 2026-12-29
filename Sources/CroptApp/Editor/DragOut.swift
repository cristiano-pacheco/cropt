import AppKit
import CroptCore
import SwiftUI

/// What a `DragOut` needs to give its image away.
struct DragOutHandlers {
  /// Called when the user is likely to drag the image out.
  var prepare: () -> Void = {}
  /// Gives the file to drag into another app, or `nil` when there is none.
  var fileForDragging: () -> URL? = { nil }
  /// Called when that drag ends, with whether another app took the file.
  var dragEnded: (Bool) -> Void = { _ in }
  /// The Capture that the image comes from, so the user can drop it on the Board.
  var capture: Thumbnail.ID?
}

/// The handle that drags the finished image into another app.
struct DragOut: View {
  /// What VoiceOver says.
  let label: String
  let handlers: DragOutHandlers
  /// Shows only the grip, for a bar without room for words.
  var isCompact = false
  @State private var isHovered = false

  var body: some View {
    HStack(spacing: Metrics.Space.medium + 2) {
      grip
      if !isCompact {
        Text("Drag out").font(.design(Typeface.pill)).foregroundStyle(DesignColor.text)
        grip
      }
    }
    .frame(width: isCompact ? 40 : 132, height: 30)
    .background { PillShape(state: isHovered ? .hover : .normal) }
    .accessibilityHidden(true)
    .overlay { DragSource(label: label, handlers: handlers) }
    .onHover {
      isHovered = $0
      if $0 { handlers.prepare() }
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
  let label: String
  let handlers: DragOutHandlers

  func makeNSView(context: Context) -> DraggableImage {
    let icon = NSImage(systemSymbolName: "photo", accessibilityDescription: nil) ?? NSImage()
    let view = DraggableImage(
      icon, label: label, isVisible: false, fileForDragging: handlers.fileForDragging,
      dragEnded: handlers.dragEnded)
    view.capture = handlers.capture
    view.toolTip = "Drag the image into another app"
    return view
  }

  func updateNSView(_ view: DraggableImage, context: Context) {}
}
