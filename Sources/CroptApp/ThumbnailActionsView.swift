import AppKit
import CoreImage
import CroptCore

/// What a Thumbnail shows under the pointer: its picture blurred under white, and the actions.
///
/// The white makes them stand out from every picture, also from a black one.
@MainActor
final class ThumbnailActionsView: NSView {
  var perform: ((ThumbnailAction) -> Void)?
  /// Called with the press when the user drags a button.
  var startDragging: ((NSEvent) -> Void)?
  /// Called with the button that opens the menu.
  var showMenu: ((NSView) -> Void)?

  private static let blurRadius: CGFloat = 5
  private static let whiteness: CGFloat = 0.74
  private static let pillWidth: CGFloat = 76
  private static let pillGap: CGFloat = 6

  private let blurred = NSImageView()
  private var blurring: Task<Void, Never>?
  private var buttons: [ThumbnailAction: PillActionButton] = [:]

  init(size: CGSize) {
    super.init(frame: CGRect(origin: .zero, size: size))
    blurred.frame = bounds
    blurred.imageScaling = .scaleAxesIndependently
    blurred.setAccessibilityElement(false)
    let white = NSView(frame: bounds)
    white.wantsLayer = true
    white.layer?.backgroundColor =
      DesignColor.surface.nsColor.withAlphaComponent(Self.whiteness).cgColor
    let more = PillActionButton(title: "More", target: nil, action: nil)
    more.showIcon("ellipsis")
    more.clicked = { [weak self, weak more] in
      if let more { self?.showMenu?(more) }
    }
    more.dragged = { [weak self] in self?.startDragging?($0) }
    let side = Metrics.pillHeight
    more.frame = CGRect(
      x: size.width - Metrics.Space.small - side, y: size.height - Metrics.Space.small - side,
      width: side, height: side)
    [blurred, white, more].forEach(addSubview)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ThumbnailActionsView is only created in code")
  }

  override var isFlipped: Bool { true }

  /// Between the buttons, clicks and drags are for the picture below.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let view = super.hitTest(point)
    return view is NSButton ? view : nil
  }

  /// Changes the titles, for example after a save.
  func show(_ all: [ThumbnailButton]) {
    for button in all {
      let view = buttons[button.action] ?? makeButton(button)
      view.title = button.title
      view.setAccessibilityLabel(button.title)
      view.needsDisplay = true
    }
  }

  private func makeButton(_ button: ThumbnailButton) -> PillActionButton {
    let view = PillActionButton(title: button.title, target: nil, action: nil)
    let action = button.action
    view.clicked = { [weak self] in self?.perform?(action) }
    view.dragged = { [weak self] in self?.startDragging?($0) }
    view.isStrong = true
    if action != .copy, action != .save { view.showIcon(button.symbol) }
    if action == .edit {
      view.isAccented = true
      view.toolTip = "Edit, or click the picture"
      // A small Thumbnail has no room for the word.
      view.showsTitleWithIcon = bounds.width >= 200
    }
    view.frame = frame(of: action, size: view.intrinsicContentSize)
    buttons[action] = view
    addSubview(view)
    return view
  }

  private func frame(of action: ThumbnailAction, size: CGSize) -> CGRect {
    let inset = Metrics.Space.small
    let farX = bounds.width - inset - size.width
    let farY = bounds.height - inset - size.height
    let pill = CGSize(width: Self.pillWidth, height: Metrics.pillHeight)
    let pillX = (bounds.width - pill.width) / 2
    return switch action {
    case .copy:
      CGRect(
        origin: CGPoint(x: pillX, y: bounds.midY - Self.pillGap / 2 - pill.height), size: pill)
    case .save: CGRect(origin: CGPoint(x: pillX, y: bounds.midY + Self.pillGap / 2), size: pill)
    case .edit: CGRect(origin: CGPoint(x: inset, y: farY), size: size)
    case .pin: CGRect(origin: CGPoint(x: farX, y: inset), size: size)
    default: CGRect(origin: CGPoint(x: inset, y: inset), size: size)
    }
  }

  // MARK: Blur

  /// Blurs `card` before the pointer comes, so the layer appears at once.
  func showBlurred(_ card: NSImage) {
    blurring?.cancel()
    blurred.image = nil
    guard let bitmap = unsafe card.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      return
    }
    blurring = Task {
      let image = await blur(bitmap)
      guard !Task.isCancelled, let image else { return }
      blurred.image = NSImage(cgImage: image, size: bounds.size)
    }
  }

  private static let context = CIContext(options: [.cacheIntermediates: false])

  private func blur(_ image: CGImage) async -> CGImage? {
    return await Self.blur(
      image, by: Self.blurRadius * CGFloat(image.width) / bounds.width, with: Self.context)
  }

  @concurrent
  private nonisolated static func blur(
    _ image: CGImage, by radius: CGFloat, with context: CIContext
  ) async -> CGImage? {
    let source = CIImage(cgImage: image)
    let result = source.clampedToExtent().applyingGaussianBlur(sigma: radius)
    return context.createCGImage(result, from: source.extent)
  }
}

/// The note in the corner of the picture at rest.
@MainActor
final class BadgeView: NSView {
  private static let height: CGFloat = 20
  private var badge: ThumbnailBadge?

  init() {
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("BadgeView is only created in code")
  }

  override var isFlipped: Bool { true }
  /// Clicks are for the picture.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ badge: ThumbnailBadge?) {
    isHidden = badge == nil
    guard badge != self.badge else { return }
    self.badge = badge
    setAccessibilityValue(text)
    setFrameSize(
      CGSize(width: textStart + label.size().width.rounded(.up) + 9, height: Self.height))
    needsDisplay = true
  }

  private var text: String {
    switch badge {
    case .edited: "Edited"
    case .size(let size): size
    case nil: ""
    }
  }
  private var textStart: CGFloat { badge == .edited ? 22 : 9 }
  private var label: NSAttributedString {
    NSAttributedString(
      string: text,
      attributes: [.font: Typeface.badge, .foregroundColor: DesignColor.text.nsColor])
  }

  override func draw(_ dirtyRect: NSRect) {
    let radius = bounds.height / 2
    DesignColor.surface.nsColor.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    let edge = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: radius, yRadius: radius)
    edge.lineWidth = 0.5
    DesignColor.swatchEdge.nsColor.setStroke()
    edge.stroke()
    label.draw(
      at: CGPoint(x: textStart, y: ((bounds.height - label.size().height) / 2).rounded()))
    guard badge == .edited else { return }
    let style = NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)
      .applying(.init(paletteColors: [DesignColor.accent.nsColor]))
    guard
      let pencil = NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)?
        .withSymbolConfiguration(style)
    else { return }
    pencil.draw(
      in: CGRect(
        x: 13 - pencil.size.width / 2, y: radius - pencil.size.height / 2,
        width: pencil.size.width, height: pencil.size.height),
      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
  }
}
