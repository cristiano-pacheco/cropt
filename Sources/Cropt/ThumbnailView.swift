import AppKit
import CroptCore

/// How a Thumbnail reports what the user does with it.
@MainActor
struct ThumbnailHandlers {
  /// Called when the user clicks a button.
  let perform: (ThumbnailAction, Thumbnail.ID) -> Void
  /// Gives the file to drag into another app, or `nil` when there is none.
  let fileForDragging: (Thumbnail.ID) -> URL?
}

/// Draws one Thumbnail: a light card with the preview above a row of buttons.
@MainActor
final class ThumbnailView: NSView {
  private static let cornerRadius: CGFloat = 10
  private static let buttonRowHeight: CGFloat = 36
  private static let padding: CGFloat = 8

  private let id: Thumbnail.ID
  private let handlers: ThumbnailHandlers
  private let buttonRow = NSStackView()
  private var shownButtons: [ThumbnailButton] = []

  init(thumbnail: Thumbnail, size: CGSize, handlers: ThumbnailHandlers) {
    self.id = thumbnail.id
    self.handlers = handlers
    super.init(frame: CGRect(origin: .zero, size: size))

    // Never larger than it was on screen, so a small Capture is not enlarged.
    let preview = DraggableImage(
      NSImage(cgImage: thumbnail.preview, size: thumbnail.sizeOnScreen),
      label: "Capture. Drag it into another app.",
      fileForDragging: { handlers.fileForDragging(thumbnail.id) })
    preview.frame = CGRect(
      x: Self.padding, y: Self.buttonRowHeight,
      width: size.width - 2 * Self.padding,
      height: size.height - Self.buttonRowHeight - Self.padding)
    addSubview(preview)

    buttonRow.translatesAutoresizingMaskIntoConstraints = false
    buttonRow.distribution = .fillEqually
    buttonRow.spacing = Self.padding
    addSubview(buttonRow)
    NSLayoutConstraint.activate([
      buttonRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
      buttonRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
      buttonRow.centerYAnchor.constraint(
        equalTo: bottomAnchor, constant: -Self.buttonRowHeight / 2),
    ])
    show(thumbnail.buttons)
  }

  /// Changes the buttons when they are not the ones on screen, for example after a save.
  func show(_ buttons: [ThumbnailButton]) {
    guard buttons != shownButtons else { return }
    shownButtons = buttons
    buttonRow.setViews(buttons.map(makeButton), in: .center)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ThumbnailView is only created in code")
  }

  override func draw(_ dirtyRect: NSRect) {
    let card = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.cornerRadius,
      yRadius: Self.cornerRadius)
    NSColor.white.setFill()
    card.fill()
    // Keeps the edge visible over a white window.
    NSColor(white: 0.75, alpha: 1).setStroke()
    card.stroke()
  }

  private func makeButton(_ button: ThumbnailButton) -> NSButton {
    let view = ActionButton(title: button.title, target: nil, action: nil)
    // Icons leave room for every action. Without its icon, the button shows its title.
    if let icon = NSImage(systemSymbolName: button.symbol, accessibilityDescription: nil) {
      view.image = icon
      view.imagePosition = .imageOnly
    }
    view.contentTintColor = .black
    view.toolTip = button.title
    view.setAccessibilityLabel(button.title)
    view.clicked = { [id, handlers] in handlers.perform(button.action, id) }
    return view
  }
}

/// A button that works on the first click, although its window never takes the keyboard.
final class ActionButton: NSButton {
  var clicked: (() -> Void)?

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func sendAction(_ action: Selector?, to target: Any?) -> Bool {
    // The second click of a double click would save a second file.
    if let event = NSApp.currentEvent, event.type == .leftMouseUp, event.clickCount > 1 {
      return true
    }
    clicked?()
    return true
  }
}

/// An image that the user can drag into another app as a file.
@MainActor
final class DraggableImage: NSImageView, NSDraggingSource {
  private let fileForDragging: () -> URL?
  /// Called when another app took the file.
  private let fileWasDropped: () -> Void
  /// Where the pointer went down, until a drag starts or the pointer goes up.
  private var press: NSEvent?

  init(
    _ image: NSImage, label: String, fileForDragging: @escaping () -> URL?,
    fileWasDropped: @escaping () -> Void = {}
  ) {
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
    // Only a copy: the file is Cropt's, and Cropt deletes it when the window it came from closes.
    context == .outsideApplication ? .copy : []
  }
}
