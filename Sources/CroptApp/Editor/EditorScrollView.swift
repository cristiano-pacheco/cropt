import AppKit

/// Scrolls the image, and keeps it in the middle when it is smaller than the window.
@MainActor
final class EditorScrollView: NSScrollView {
  init(showing canvas: EditorCanvas) {
    super.init(frame: .zero)
    contentView = CenteringClipView()
    documentView = canvas
    hasVerticalScroller = true
    hasHorizontalScroller = true
    autohidesScrollers = true
    backgroundColor = EditorCanvas.surroundings
    // It starts below the bar, so macOS has nothing to blur where the image meets the title bar.
    automaticallyAdjustsContentInsets = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("EditorScrollView is only created in code")
  }
}

private final class CenteringClipView: NSClipView {
  override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
    var bounds = super.constrainBoundsRect(proposedBounds)
    guard let document = documentView?.frame else { return bounds }
    if document.width < bounds.width {
      bounds.origin.x = (document.width - bounds.width) / 2
    }
    if document.height < bounds.height {
      bounds.origin.y = (document.height - bounds.height) / 2
    }
    return backingAlignedRect(bounds, options: .alignAllEdgesNearest)
  }
}
