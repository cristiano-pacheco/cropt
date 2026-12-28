import AppKit
import CroptCore

/// Draws the preview of a Scrolling Capture above its size, a message, and the buttons.
@MainActor
final class ScrollingControlsView: NSView {
  private static let padding: CGFloat = 12
  private static let messageHeight: CGFloat = 52

  private let choose: (ScrollingChoice) -> Void
  private let preview = NSImageView()
  private let dimensions = NSTextField(labelWithString: "")
  private let message = NSTextField(wrappingLabelWithString: "")
  private let messageCard = NSBox()
  private var buttons: [NSButton] = []

  /// Calls `choose` when the user clicks a button.
  init(previewSize: CGSize, choose: @escaping (ScrollingChoice) -> Void) {
    self.choose = choose
    super.init(frame: .zero)

    // The end of the image stays at the same place once the preview is full.
    preview.imageAlignment = .alignTop
    preview.imageScaling = .scaleNone
    preview.wantsLayer = true
    preview.layer?.backgroundColor = DesignColor.canvas.nsColor.cgColor
    preview.layer?.cornerRadius = Metrics.rowRadius
    preview.layer?.masksToBounds = true
    preview.layer?.borderWidth = 0.5
    preview.layer?.borderColor = DesignColor.surfaceEdge.nsColor.cgColor
    preview.setAccessibilityLabel("Preview of the end of the image")

    dimensions.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    dimensions.textColor = DesignColor.text.nsColor
    dimensions.alignment = .center

    message.font = Typeface.secondary
    message.alignment = .center
    messageCard.boxType = .custom
    messageCard.borderWidth = 0
    messageCard.cornerRadius = Metrics.rowRadius
    messageCard.contentViewMargins = CGSize(width: 8, height: 6)
    messageCard.contentView = message

    let finish = makeButton("Finish", choosing: .finish)
    finish.isPrimary = true
    // There is nothing to keep before the first image. `show` turns it on.
    finish.isEnabled = false
    let buttonRow = NSStackView(views: [makeButton("Cancel", choosing: .cancel), finish])
    buttonRow.distribution = .fillEqually
    buttonRow.spacing = Metrics.Space.small

    let column = NSStackView(views: [preview, dimensions, messageCard, buttonRow])
    column.orientation = .vertical
    column.spacing = 8
    addSubview(column)
    NSLayoutConstraint.activate([
      column.topAnchor.constraint(equalTo: topAnchor, constant: Self.padding),
      column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
      column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
      preview.heightAnchor.constraint(equalToConstant: previewSize.height),
      messageCard.heightAnchor.constraint(equalToConstant: Self.messageHeight),
    ])
    for view in [preview, dimensions, messageCard, buttonRow] {
      view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
    }
    dimensions.stringValue = "Starting…"
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ScrollingControlsView is only created in code")
  }

  func show(_ progress: ScrollingProgress) {
    if let image = progress.preview {
      // The preview has 2 pixels per point.
      let size = CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
      preview.image = NSImage(cgImage: image, size: size)
    }
    dimensions.stringValue = progress.dimensions
    message.stringValue = progress.message
    messageCard.fillColor =
      (progress.isWarning ? DesignColor.warningTint : .none).nsColor
    message.textColor =
      (progress.isWarning ? DesignColor.text : .textSecondary).nsColor
    for button in buttons { button.isEnabled = progress.canChoose }
  }

  override func draw(_ dirtyRect: NSRect) {
    drawCard(cornerRadius: Metrics.thumbnailRadius)
  }

  private func makeButton(_ title: String, choosing choice: ScrollingChoice) -> PillActionButton {
    let button = PillActionButton(title: title, target: nil, action: nil)
    button.clicked = { [choose] in choose(choice) }
    buttons.append(button)
    return button
  }
}
