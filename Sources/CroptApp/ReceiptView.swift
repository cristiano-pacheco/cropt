import AppKit
import CroptCore

/// Draws a Receipt: what happened, and a link that brings the Capture back.
@MainActor
final class ReceiptView: NSView, PointerFollowing {
  private static let margin: CGFloat = 13
  private static let symbolSize: CGFloat = 16

  private let receipt: Receipt
  private let holdReceipt: (Thumbnail.ID, Bool) -> Void
  var isUnderPointer = false {
    didSet { if isUnderPointer != oldValue { holdReceipt(receipt.id, isUnderPointer) } }
  }

  init(_ receipt: Receipt, size: CGSize, handlers: ThumbnailHandlers) {
    self.receipt = receipt
    holdReceipt = handlers.holdReceipt
    super.init(frame: CGRect(origin: .zero, size: size))

    let title = NSTextField(labelWithString: receipt.title)
    title.font = Typeface.primaryPill
    title.textColor = DesignColor.text.nsColor
    let link = LinkButton(receipt.actionTitle)
    link.clicked = { receipt.captures.forEach(handlers.bringBack) }
    for view in [title, link] {
      view.translatesAutoresizingMaskIntoConstraints = false
      addSubview(view)
      view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
    }
    let symbol = NSImageView(image: Self.disc(isSuccess: receipt.isSuccess))
    symbol.setAccessibilityElement(false)
    symbol.frame = CGRect(
      x: Self.margin, y: (size.height - Self.symbolSize) / 2, width: Self.symbolSize,
      height: Self.symbolSize)
    addSubview(symbol)
    let start = Self.margin + Self.symbolSize + Metrics.Space.small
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

  /// A white tick on green, or a white cross on grey.
  private static func disc(isSuccess: Bool) -> NSImage {
    let side = symbolSize
    return NSImage(size: CGSize(width: side, height: side), flipped: false) { bounds in
      (isSuccess ? DesignColor.success : .textSecondary).nsColor.setFill()
      NSBezierPath(ovalIn: bounds).fill()
      let mark = NSBezierPath()
      if isSuccess {
        mark.move(to: CGPoint(x: 4.6, y: 7.8))
        mark.line(to: CGPoint(x: 7, y: 5.2))
        mark.line(to: CGPoint(x: 11.4, y: 10.8))
      } else {
        mark.move(to: CGPoint(x: 5.4, y: 5.4))
        mark.line(to: CGPoint(x: 10.6, y: 10.6))
        mark.move(to: CGPoint(x: 5.4, y: 10.6))
        mark.line(to: CGPoint(x: 10.6, y: 5.4))
      }
      mark.lineWidth = 1.6
      mark.lineCapStyle = .round
      mark.lineJoinStyle = .round
      DesignColor.onAccent.nsColor.setStroke()
      mark.stroke()
      return true
    }
  }

  override func mouseEntered(with event: NSEvent) { isUnderPointer = true }
  override func mouseExited(with event: NSEvent) { isUnderPointer = false }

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
