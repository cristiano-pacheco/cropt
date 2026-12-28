import AppKit

/// An image that the user can drag into another app as a file.
@MainActor
final class DraggableImage: NSImageView, NSDraggingSource {
  private let fileForDragging: () -> URL?
  /// Called when another app took the file.
  private let fileWasDropped: () -> Void
  /// Whether it shows its image. The image always follows the pointer during a drag.
  private let isVisible: Bool
  /// Where the pointer went down, until a drag starts or the pointer goes up.
  private var press: NSEvent?

  init(
    _ image: NSImage, label: String, isVisible: Bool = true, fileForDragging: @escaping () -> URL?,
    fileWasDropped: @escaping () -> Void = {}
  ) {
    self.isVisible = isVisible
    self.fileForDragging = fileForDragging
    self.fileWasDropped = fileWasDropped
    super.init(frame: .zero)
    self.image = image
    imageScaling = .scaleProportionallyDown
    setAccessibilityLabel(label)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("DraggableImage is only created in code")
  }

  override func draw(_ dirtyRect: NSRect) {
    if isVisible { super.draw(dirtyRect) }
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    press = event
  }

  override func mouseDragged(with event: NSEvent) {
    // A click with a shaky hand is not a drag.
    guard let press, isDrag(from: press.locationInWindow, to: event.locationInWindow) else {
      return
    }
    self.press = nil
    guard let item = makeDraggingItem() else { return }
    beginDraggingSession(with: [item], event: press, source: self)
  }

  override func mouseUp(with event: NSEvent) {
    press = nil
  }

  /// The file with the whole image, shown as the preview while it is dragged.
  private func makeDraggingItem() -> NSDraggingItem? {
    guard let file = fileForDragging(), let image else { return nil }
    let item = NSDraggingItem(pasteboardWriter: file as NSURL)
    let scale = min(1, bounds.width / image.size.width, bounds.height / image.size.height)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let origin = CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
    item.setDraggingFrame(CGRect(origin: origin, size: size), contents: image)
    return item
  }

  private func isDrag(from start: CGPoint, to end: CGPoint) -> Bool {
    hypot(end.x - start.x, end.y - start.y) > 3
  }

  func draggingSession(
    _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
  ) {
    if operation != [] { fileWasDropped() }
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    // Only a copy: the file is Cropt's, and Cropt deletes it soon after the drop.
    context == .outsideApplication ? .copy : []
  }
}
