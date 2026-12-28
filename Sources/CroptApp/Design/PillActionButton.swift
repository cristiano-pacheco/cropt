import AppKit

/// The pill for windows that are drawn with AppKit, such as a Thumbnail. It works on the first
/// click, although its window never takes the keyboard.
final class PillActionButton: ActionButton {
  var isPrimary = false { didSet { needsDisplay = true } }
  /// Draws the content in the accent colour, for what the user looks for most.
  var isAccented = false { didSet { needsDisplay = true } }
  /// Heavier text, for a pill that is not in a bar.
  var isStrong = false { didSet { needsDisplay = true } }
  /// Draws the title beside the icon. Otherwise a button with an icon is a disc.
  var showsTitleWithIcon = false {
    didSet {
      invalidateIntrinsicContentSize()
      needsDisplay = true
    }
  }
  /// Draws the button in one state, for the picture of all states.
  var shownState: ControlState? { didSet { needsDisplay = true } }
  private var isHovered = false { didSet { needsDisplay = true } }

  private var look: ControlState {
    shownState
      ?? ControlState(
        isEnabled: isEnabled, isChosen: false, isPressed: isHighlighted, isHovered: isHovered)
  }

  private var contentColor: NSColor {
    if isPrimary { return DesignColor.onAccent.nsColor }
    if look == .disabled { return DesignColor.disabled.nsColor }
    return (isAccented ? DesignColor.accent : .text).nsColor
  }

  override var isFlipped: Bool { true }
  override var intrinsicContentSize: NSSize {
    let titleWidth = label.size().width.rounded(.up)
    let width: CGFloat =
      if image == nil {
        max(Metrics.pillWidth, titleWidth + 28)
      } else {
        showsTitleWithIcon ? titleWidth + 38 : Metrics.pillHeight
      }
    return NSSize(width: width, height: Metrics.pillHeight)
  }
  // The shadow is outside.
  override var clipsToBounds: Bool {
    get { false }
    set {}
  }

  private var label: NSAttributedString {
    NSAttributedString(
      string: title,
      attributes: [
        .font: isPrimary || isStrong ? Typeface.primaryPill : Typeface.pill,
        .foregroundColor: contentColor,
      ])
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(
      NSTrackingArea(
        // The visible rectangle reaches beyond the button, because its shadow does.
        rect: bounds, options: [.activeAlways, .mouseEnteredAndExited], owner: self))
  }

  override func mouseEntered(with event: NSEvent) { isHovered = true }
  override func mouseExited(with event: NSEvent) { isHovered = false }

  override var focusRingMaskBounds: NSRect { .zero }

  override func draw(_ dirtyRect: NSRect) {
    let shape = NSBezierPath(
      roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
    NSGraphicsContext.saveGraphicsState()
    Elevation.pill.nsShadow.set()
    (isPrimary ? look.primaryBackground : DesignColor.surface).nsColor.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    if !isPrimary {
      look.overlay.nsColor.setFill()
      shape.fill()
      let isStrong = DisplayOptions.current.increasesContrast
      let width: CGFloat = isStrong ? 1 : 0.5
      let edge = NSBezierPath(
        roundedRect: bounds.insetBy(dx: width / 2, dy: width / 2),
        xRadius: (bounds.height - width) / 2, yRadius: (bounds.height - width) / 2)
      edge.lineWidth = width
      (isStrong ? DesignColor.strongEdge : .pillEdge).nsColor.setStroke()
      edge.stroke()
    }
    drawContent()
    let isFocused = unsafe window?.firstResponder === self && window?.isKeyWindow == true
    if isFocused || shownState == .focused { drawRing() }
  }

  private func drawContent() {
    guard let image else {
      let size = label.size()
      label.draw(
        at: CGPoint(
          x: (bounds.width - size.width) / 2, y: ((bounds.height - size.height) / 2).rounded()))
      return
    }
    let configuration = NSImage.SymbolConfiguration(
      pointSize: Typeface.thumbnailIcon.pointSize, weight: .semibold
    ).applying(.init(paletteColors: [contentColor]))
    let icon = image.withSymbolConfiguration(configuration) ?? image
    // The icon has its middle where it would be in a disc.
    let middle = showsTitleWithIcon ? Metrics.pillHeight / 2 + 1 : bounds.width / 2
    if showsTitleWithIcon {
      label.draw(
        at: CGPoint(x: 26, y: ((bounds.height - label.size().height) / 2).rounded()))
    }
    icon.draw(
      in: CGRect(
        x: middle - icon.size.width / 2, y: (bounds.height - icon.size.height) / 2,
        width: icon.size.width, height: icon.size.height),
      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
  }

  private func drawRing() {
    let ring = bounds.insetBy(dx: -1.5 * Metrics.focusRing, dy: -1.5 * Metrics.focusRing)
    let path = NSBezierPath(
      roundedRect: ring, xRadius: ring.height / 2, yRadius: ring.height / 2)
    path.lineWidth = Metrics.focusRing
    DesignColor.accent.nsColor.setStroke()
    path.stroke()
  }
}
