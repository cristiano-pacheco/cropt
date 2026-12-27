import AppKit
import CroptCore

/// How a Thumbnail reports what the user does with it.
@MainActor
struct ThumbnailHandlers {
  /// Called when the user clicks a button.
  let perform: (ThumbnailAction, Thumbnail.ID) -> Void
  /// Called when the user is likely to drag the image out.
  let prepareForDragging: (Thumbnail.ID) -> Void
  /// Gives the file to drag into another app, or `nil` when there is none.
  let fileForDragging: (Thumbnail.ID) -> URL?
  /// Called when another app took that file.
  let fileWasDropped: (Thumbnail.ID) -> Void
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
      fileForDragging: { handlers.fileForDragging(thumbnail.id) },
      fileWasDropped: { handlers.fileWasDropped(thumbnail.id) })
    preview.frame = CGRect(
      x: Self.padding, y: Self.buttonRowHeight,
      width: size.width - 2 * Self.padding,
      height: size.height - Self.buttonRowHeight - Self.padding)
    addSubview(preview)

    buttonRow.translatesAutoresizingMaskIntoConstraints = false
    buttonRow.distribution = .fillEqually
    buttonRow.spacing = Self.padding / 2
    addSubview(buttonRow)
    NSLayoutConstraint.activate([
      buttonRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
      buttonRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
      buttonRow.centerYAnchor.constraint(
        equalTo: bottomAnchor, constant: -Self.buttonRowHeight / 2),
    ])
    show(thumbnail.buttons)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
  }

  override func mouseEntered(with event: NSEvent) {
    handlers.prepareForDragging(id)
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
    // Icons leave room for every action.
    view.showIcon(button.symbol)
    // In a small Thumbnail the buttons are narrower than macOS wants. Otherwise they would widen
    // it.
    view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    view.clicked = { [id, handlers] in handlers.perform(button.action, id) }
    return view
  }
}
