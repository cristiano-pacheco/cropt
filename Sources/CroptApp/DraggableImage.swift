import AppKit

/// An image that the user can drag into another app as a file.
@MainActor
final class DraggableImage: NSImageView, NSDraggingSource {
  private let fileForDragging: () -> URL?
  /// Called when the drag ends, with whether another app took the file.
  private let dragEnded: (Bool) -> Void
  /// Called when the user clicks the image, if that does something.
  var clicked: (() -> Void)?
  /// What follows the pointer during a drag, and where it is in this view. Without it, the image.
  var dragged: (image: NSImage, frame: CGRect)?
  /// Whether it shows its image. The image always follows the pointer during a drag.
  private let isVisible: Bool
  /// Where the pointer went down, until a drag starts or the pointer goes up.
  private var press: NSEvent?

  init(
    _ image: NSImage, label: String, isVisible: Bool = true, fileForDragging: @escaping () -> URL?,
    dragEnded: @escaping (Bool) -> Void
  ) {
    self.isVisible = isVisible
    self.fileForDragging = fileForDragging
    self.dragEnded = dragEnded
    super.init(frame: .zero)
    self.image = image
    imageScaling = .scaleProportionallyDown
    // By itself it has none.
    setAccessibilityRole(.image)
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
    guard let press, event.isDrag(from: press) else { return }
    self.press = nil
    startDragging(from: press)
  }

  /// Drags the image out. `press` is where the pointer went down, on this view or on one above it.
  func startDragging(from press: NSEvent) {
    guard let item = makeDraggingItem() else { return }
    beginDraggingSession(with: [item], event: press, source: self)
  }

  override func mouseUp(with event: NSEvent) {
    // Without a press, the click began before the Thumbnail was here.
    if press != nil { clicked?() }
    press = nil
  }

  /// The file with the whole image, shown as the preview while it is dragged.
  private func makeDraggingItem() -> NSDraggingItem? {
    guard let image, let file = fileForDragging() else { return nil }
    let item = NSDraggingItem(pasteboardWriter: file as NSURL)
    if let dragged {
      item.setDraggingFrame(dragged.frame, contents: dragged.image)
      return item
    }
    let scale = min(1, bounds.width / image.size.width, bounds.height / image.size.height)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let origin = CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
    item.setDraggingFrame(CGRect(origin: origin, size: size), contents: image)
    return item
  }

  override func accessibilityPerformPress() -> Bool {
    clicked?()
    return clicked != nil
  }

  func draggingSession(
    _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
  ) {
    dragEnded(operation != [])
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    // Only a copy: the file is Cropt's, and Cropt deletes it soon after the drop.
    context == .outsideApplication ? .copy : []
  }
}

extension NSEvent {
  /// Whether the pointer is so far from where it went down that this is no click with a shaky hand.
  func isDrag(from press: NSEvent) -> Bool {
    hypot(
      locationInWindow.x - press.locationInWindow.x, locationInWindow.y - press.locationInWindow.y)
      > 3
  }
}
