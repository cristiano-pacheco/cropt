import AppKit
import CroptCore

/// How a Thumbnail reports what the user does with it.
@MainActor
struct ThumbnailHandlers {
  /// Called when the user clicks a button.
  let perform: (ThumbnailAction, Thumbnail.ID) -> Void
  /// Called when the user wants a closed Capture back.
  let bringBack: (Thumbnail.ID) -> Void
  /// Called when the pointer comes over a Receipt, and when it leaves.
  let holdReceipt: (Thumbnail.ID, Bool) -> Void
  /// Called when the user is likely to drag the image out.
  let prepareForDragging: (Thumbnail.ID) -> Void
  /// Gives the file to drag into another app, or `nil` when there is none.
  let fileForDragging: (Thumbnail.ID) -> URL?
  /// Called when that drag ends, with whether another app took the file.
  let dragEnded: (Thumbnail.ID, Bool) -> Void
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
  private let preview: DraggableImage
  private var shownButtons: [ThumbnailButton] = []

  init(thumbnail: Thumbnail, size: CGSize, handlers: ThumbnailHandlers) {
    self.id = thumbnail.id
    self.handlers = handlers
    preview = DraggableImage(
      Self.image(of: thumbnail),
      label: "Capture. Drag it into another app.",
      fileForDragging: { handlers.fileForDragging(thumbnail.id) },
      dragEnded: { handlers.dragEnded(thumbnail.id, $0) })
    super.init(frame: CGRect(origin: .zero, size: size))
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
    show(thumbnail)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
  }

  override func mouseEntered(with event: NSEvent) {
    handlers.prepareForDragging(id)
  }

  /// Never larger than it was on screen, so a small Capture is not enlarged. While Cropt still
  /// draws an edited image, a pencil takes its place.
  private static func image(of thumbnail: Thumbnail) -> NSImage {
    if let preview = thumbnail.preview {
      return NSImage(cgImage: preview, size: thumbnail.sizeOnScreen)
    }
    return NSImage(systemSymbolName: "pencil", accessibilityDescription: nil) ?? NSImage()
  }

  /// Changes the picture and the buttons, for example after an edit or a save.
  func show(_ thumbnail: Thumbnail) {
    preview.image = Self.image(of: thumbnail)
    let buttons = thumbnail.buttons
    guard buttons != shownButtons else { return }
    shownButtons = buttons
    buttonRow.setViews(buttons.map(makeButton), in: .center)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ThumbnailView is only created in code")
  }

  override func draw(_ dirtyRect: NSRect) {
    drawCard(cornerRadius: Self.cornerRadius)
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
