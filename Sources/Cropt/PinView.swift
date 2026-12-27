import AppKit
import CroptCore

/// Draws one Pin, with its buttons and its options. `PinPanel` moves and resizes it.
@MainActor
final class PinView: NSView {
  /// The opacity to tick in the options. The window applies it.
  var opacity = PinOpacity.full
  /// Called whenever the Pin is drawn, with whether its window has a shadow.
  var shadowChanged: ((Bool) -> Void)?

  private let image: CGImage
  private let settings: AppSettings
  private let perform: (PinAction) -> Void
  /// The buttons, visible while the pointer is over the Pin.
  private let controls = NSStackView()

  init(
    pin: Pin, size: CGSize, settings: AppSettings, perform: @escaping (PinAction) -> Void
  ) {
    image = pin.image
    self.settings = settings
    self.perform = perform
    super.init(frame: CGRect(origin: .zero, size: size))
    wantsLayer = true
    addControls()
    addTrackingArea(
      NSTrackingArea(
        rect: .zero,
        options: [
          .activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved, .cursorUpdate,
        ],
        owner: self))
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    setAccessibilityLabel("Pinned capture")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("PinView is only created in code")
  }

  // MARK: Drawing

  override var wantsUpdateLayer: Bool { true }

  /// macOS calls this again when a setting read here changes, so open Pins follow the settings.
  override func updateLayer() {
    guard let layer else { return }
    layer.contents = image
    layer.contentsGravity = .resize
    layer.masksToBounds = true
    layer.cornerRadius = min(settings[.pinCornerRadius], min(bounds.width, bounds.height) / 2)
    layer.borderWidth = settings[.pinHasBorder] ? 1 : 0
    layer.borderColor = NSColor(white: 0.4, alpha: 1).cgColor
    shadowChanged?(settings[.pinHasShadow])
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    // A small Pin has less room for round corners.
    needsDisplay = true
  }

  // MARK: Buttons

  private func addControls() {
    controls.setViews(
      [
        makeButton("Pin Options", symbol: "ellipsis") { [weak self] in self?.showOptions() },
        makeButton("Close Pin", symbol: "xmark") { [weak self] in self?.perform(.close) },
      ], in: .center)
    controls.spacing = 4
    controls.isHidden = true
    controls.translatesAutoresizingMaskIntoConstraints = false
    addSubview(controls)
    // Inside the edge that resizes the Pin.
    NSLayoutConstraint.activate([
      controls.topAnchor.constraint(equalTo: topAnchor, constant: 10),
      controls.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
    ])
  }

  private func makeButton(
    _ title: String, symbol: String, clicked: @escaping () -> Void
  ) -> NSButton {
    let button = RoundButton(title: title, target: nil, action: nil)
    if let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
      button.image = icon
      button.imagePosition = .imageOnly
    }
    button.isBordered = false
    button.contentTintColor = .black
    // A white disc keeps the icon legible over any image.
    button.wantsLayer = true
    button.layer?.backgroundColor = NSColor.white.cgColor
    button.layer?.borderColor = NSColor(white: 0.6, alpha: 1).cgColor
    button.layer?.borderWidth = 1
    button.layer?.cornerRadius = 11
    button.widthAnchor.constraint(equalToConstant: 22).isActive = true
    button.heightAnchor.constraint(equalToConstant: 22).isActive = true
    button.toolTip = title
    button.setAccessibilityLabel(title)
    button.clicked = clicked
    return button
  }

  override func mouseEntered(with event: NSEvent) {
    // On a smaller Pin the buttons would leave nothing to grab. It still has the menu.
    controls.isHidden = bounds.width < 90 || bounds.height < 50
  }

  override func mouseExited(with event: NSEvent) {
    controls.isHidden = true
  }

  // MARK: Options

  /// macOS shows this menu for a right click.
  override func menu(for event: NSEvent) -> NSMenu? {
    makeOptions()
  }

  /// VoiceOver uses this, because the buttons only appear under the pointer.
  override func accessibilityPerformShowMenu() -> Bool {
    showOptions()
    return true
  }

  private func showOptions() {
    makeOptions().popUp(
      positioning: nil, at: CGPoint(x: controls.frame.minX, y: controls.frame.minY - 4), in: self)
  }

  private func makeOptions() -> NSMenu {
    let menu = NSMenu()
    menu.appearance = NSAppearance(named: .aqua)
    menu.addItem(.sectionHeader(title: "Opacity"))
    for choice in PinOpacity.allCases {
      let item = NSMenuItem(
        title: choice.title, action: #selector(chooseOpacity), keyEquivalent: "")
      item.target = self
      item.tag = choice.rawValue
      item.state = choice == opacity ? .on : .off
      menu.addItem(item)
    }
    menu.addItem(.separator())
    let close = NSMenuItem(title: "Close Pin", action: #selector(closePin), keyEquivalent: "")
    close.target = self
    menu.addItem(close)
    return menu
  }

  @objc private func chooseOpacity(_ item: NSMenuItem) {
    guard let choice = PinOpacity(rawValue: item.tag) else { return }
    perform(.setOpacity(choice))
  }

  @objc private func closePin() {
    perform(.close)
  }

  // MARK: Pointer

  /// Works on the first click, although the window never takes the keyboard. The window moves and
  /// resizes itself.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func cursorUpdate(with event: NSEvent) {
    updateCursor(for: event)
  }

  override func mouseMoved(with event: NSEvent) {
    updateCursor(for: event)
  }

  private func updateCursor(for event: NSEvent) {
    guard let handle = PinHandle(at: event.locationInWindow, in: bounds.size) else {
      return NSCursor.arrow.set()
    }
    NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
  }
}

/// A button whose layer is exactly as large as its constraints say, so its disc is round.
private final class RoundButton: ActionButton {
  override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }
}

extension PinHandle {
  fileprivate var cursorPosition: NSCursor.FrameResizePosition {
    switch self {
    case .topLeft: .topLeft
    case .top: .top
    case .topRight: .topRight
    case .left: .left
    case .right: .right
    case .bottomLeft: .bottomLeft
    case .bottom: .bottom
    case .bottomRight: .bottomRight
    }
  }
}
