import AppKit
import CroptCore

/// Draws a Receipt: what happened, and a link that brings the Capture back.
@MainActor
final class ReceiptView: NSView {
  private static let margin: CGFloat = 13
  private static let symbolSize: CGFloat = 17

  private let receipt: Receipt
  private let holdReceipt: (Thumbnail.ID, Bool) -> Void

  init(_ receipt: Receipt, size: CGSize, handlers: ThumbnailHandlers) {
    self.receipt = receipt
    holdReceipt = handlers.holdReceipt
    super.init(frame: CGRect(origin: .zero, size: size))

    let title = NSTextField(labelWithString: receipt.title)
    title.font = Typeface.primaryPill
    title.textColor = DesignColor.text.nsColor
    let link = LinkButton(receipt.actionTitle)
    link.clicked = { handlers.bringBack(receipt.id) }
    for view in [title, link] {
      view.translatesAutoresizingMaskIntoConstraints = false
      addSubview(view)
      view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
    }
    var start = Self.margin
    if receipt.isSuccess {
      let tick = NSImageView(image: Self.tick)
      tick.setAccessibilityElement(false)
      tick.frame = CGRect(
        x: start, y: (size.height - Self.symbolSize) / 2, width: Self.symbolSize,
        height: Self.symbolSize)
      addSubview(tick)
      start += Self.symbolSize + Metrics.Space.small
    }
    NSLayoutConstraint.activate([
      title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: start),
      link.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.Space.small),
    ])
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ReceiptView is only created in code")
  }

  /// White on green, so it is as easy to see as the text beside it.
  private static var tick: NSImage {
    let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
      .applying(.init(paletteColors: [DesignColor.onAccent.nsColor, DesignColor.success.nsColor]))
    return NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?
      .withSymbolConfiguration(configuration) ?? NSImage()
  }

  override func mouseEntered(with event: NSEvent) { holdReceipt(receipt.id, true) }
  override func mouseExited(with event: NSEvent) { holdReceipt(receipt.id, false) }

  /// Call it when the panel appears. The pointer is often there already, because the user just
  /// clicked in this place, and then macOS only tells when it leaves.
  func lookForPointer() {
    guard let window = unsafe window else { return }
    let pointer = convert(window.mouseLocationOutsideOfEventStream, from: nil)
    holdReceipt(receipt.id, bounds.contains(pointer))
  }

  override func draw(_ dirtyRect: NSRect) {
    drawCard(cornerRadius: Metrics.thumbnailRadius)
  }

  /// Tells VoiceOver, because the user looks elsewhere.
  func announce() {
    unsafe NSAccessibility.post(
      element: NSApplication.shared, notification: .announcementRequested,
      userInfo: [
        .announcement: "\(receipt.title). \(receipt.actionTitle)?",
        .priority: NSAccessibilityPriorityLevel.high.rawValue,
      ])
  }
}

/// A word in the accent colour that works like a button.
private final class LinkButton: ActionButton {
  private var isHovered = false { didSet { needsDisplay = true } }

  init(_ title: String) {
    super.init(frame: .zero)
    self.title = title
    isBordered = false
    setButtonType(.momentaryChange)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("LinkButton is only created in code")
  }

  override func mouseEntered(with event: NSEvent) { isHovered = true }
  override func mouseExited(with event: NSEvent) { isHovered = false }

  private var label: NSAttributedString {
    let color: DesignColor =
      isHighlighted ? .accentPressed : isHovered ? .accentHover : .accent
    return NSAttributedString(
      string: title,
      attributes: [.font: Typeface.primaryPill, .foregroundColor: color.nsColor])
  }

  override var intrinsicContentSize: NSSize {
    NSSize(width: label.size().width.rounded(.up) + 12, height: Metrics.pillHeight)
  }

  override func draw(_ dirtyRect: NSRect) {
    if isHighlighted || isHovered {
      (isHighlighted ? DesignColor.pressed : .hover).nsColor.setFill()
      NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        .fill()
    }
    let size = label.size()
    label.draw(
      at: CGPoint(
        x: (bounds.width - size.width) / 2, y: ((bounds.height - size.height) / 2).rounded()))
  }
}
