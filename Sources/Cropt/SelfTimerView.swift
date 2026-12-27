import AppKit

/// Draws the seconds left beside how to cancel. A click anywhere on it cancels.
@MainActor
final class SelfTimerView: NSView {
  private static let cornerRadius: CGFloat = 12

  private let cancel: () -> Void
  private let number = NSTextField(labelWithString: "")

  /// Calls `cancel` on a click. `escapeCancels` says whether to mention Escape.
  init(escapeCancels: Bool, cancel: @escaping () -> Void) {
    self.cancel = cancel
    super.init(frame: .zero)

    number.font = .monospacedDigitSystemFont(ofSize: 40, weight: .semibold)
    number.textColor = .black
    number.alignment = .center
    // Wide enough for two digits, so the text beside it never moves.
    number.widthAnchor.constraint(equalToConstant: 60).isActive = true

    let title = NSTextField(labelWithString: "Capturing soon")
    title.font = .systemFont(ofSize: 14, weight: .semibold)
    title.textColor = .black
    let hint = NSTextField(
      labelWithString: escapeCancels ? "Click here or press Esc to cancel" : "Click here to cancel")
    hint.font = .systemFont(ofSize: 13)
    hint.textColor = .black

    let text = NSStackView(views: [title, hint])
    text.orientation = .vertical
    text.alignment = .leading
    text.spacing = 2
    let row = NSStackView(views: [number, text])
    row.spacing = 10
    row.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 18)
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)
    NSLayoutConstraint.activate([
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
    ])

    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel("Cancel the Self-Timer")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("SelfTimerView is only created in code")
  }

  func show(secondsLeft: Int) {
    number.stringValue = String(secondsLeft)
    setAccessibilityValue("\(secondsLeft) seconds left")
  }

  override func draw(_ dirtyRect: NSRect) {
    let card = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.cornerRadius,
      yRadius: Self.cornerRadius)
    NSColor.white.setFill()
    card.fill()
    // Keeps the edge visible over a white window.
    NSColor(white: 0.6, alpha: 1).setStroke()
    card.stroke()
  }

  // The labels must not keep a click for themselves.
  override func hitTest(_ point: NSPoint) -> NSView? {
    super.hitTest(point) == nil ? nil : self
  }

  // Cropt is never the active app here, and the first click has to count.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    cancel()
  }

  override func accessibilityPerformPress() -> Bool {
    cancel()
    return true
  }
}
