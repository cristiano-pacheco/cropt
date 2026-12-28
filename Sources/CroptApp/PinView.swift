import AppKit
import CroptCore

/// Draws one Pin, with its buttons and its options. `PinPanel` moves and resizes it.
@MainActor
final class PinView: NSView {
  /// How solid the image is. The buttons are always solid, so they stay legible.
  private var opacity = PinOpacity.full {
    didSet { needsDisplay = true }
  }
  /// Called whenever the Pin is drawn, with whether its window has a shadow.
  var shadowChanged: ((Bool) -> Void)?

  /// The buttons stay inside the edge that resizes the Pin.
  private static let buttonInset: CGFloat = 10

  /// Draws the image, behind the buttons.
  private let picture = CALayer()
  private let image: CGImage
  private var scroll = PinScroll()
  /// The part of the image in `picture`, in pixels.
  private var shownPart: CGRect?
  private let settings: AppSettings
  private let perform: (PinAction) -> Void
  /// The buttons, visible while the pointer is over the Pin.
  private let controls = NSStackView()
  private static let copySymbol = "doc.on.doc"
  private lazy var copyButton = makeButton(PinAction.copy.title, symbol: Self.copySymbol) {
    [weak self] in self?.perform(.copy)
  }
  private var isPointerInside = false

  init(
    pin: Pin, size: CGSize, settings: AppSettings, perform: @escaping (PinAction) -> Void
  ) {
    self.settings = settings
    self.perform = perform
    image = pin.image
    super.init(frame: CGRect(origin: .zero, size: size))
    wantsLayer = true
    picture.contentsGravity = .resize
    picture.masksToBounds = true
    picture.borderColor = NSColor(white: 0.4, alpha: 1).cgColor
    picture.zPosition = -1
    layer?.addSublayer(picture)
    addControls()
    // VoiceOver has no pointer, so the actions are here too.
    setAccessibilityCustomActions(
      (Pin.menu + Pin.closingMenu).map { action in
        NSAccessibilityCustomAction(name: action.title) {
          perform(action)
          return true
        }
      })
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

  func show(_ pin: Pin) {
    opacity = pin.opacity
    // Save is only in the menu, so this button also says that a save worked.
    let title =
      switch pin.confirmed {
      case .copy: "Copied"
      case .save: "Saved"
      default: PinAction.copy.title
      }
    copyButton.title = title
    copyButton.showIcon(pin.confirmed == nil ? Self.copySymbol : "checkmark")
  }

  // MARK: Drawing

  override var wantsUpdateLayer: Bool { true }

  /// macOS calls this again when a setting read here changes, so open Pins follow the settings.
  override func updateLayer() {
    CATransaction.begin()
    // Otherwise the image would trail behind the window while it is resized.
    CATransaction.setDisableActions(true)
    picture.frame = bounds
    showVisiblePart()
    picture.opacity = Float(opacity.fraction)
    // A small Pin has less room for round corners.
    picture.cornerRadius = min(settings[.pinCornerRadius], min(bounds.width, bounds.height) / 2)
    picture.borderWidth = settings[.pinHasBorder] ? 1 : 0
    CATransaction.commit()
    shadowChanged?(settings[.pinHasShadow])
  }

  private var imageSize: CGSize { CGSize(width: image.width, height: image.height) }

  /// Gives the layer only what it shows. A Scrolling Capture can be taller than a layer can draw.
  private func showVisiblePart() {
    let part = scroll.visiblePart(of: imageSize, in: bounds.size).integral
    guard part != shownPart else { return }
    shownPart = part
    picture.contents = image.cropping(to: part) ?? image
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsDisplay = true
    updateControls()
  }

  // MARK: Buttons

  private func addControls() {
    controls.setViews(
      [
        copyButton,
        makeButton("Pin Options", symbol: "ellipsis") { [weak self] in self?.showOptions() },
        makeButton("Close Pin", symbol: "xmark") { [weak self] in self?.perform(.close) },
      ], in: .center)
    controls.spacing = 4
    controls.isHidden = true
    controls.translatesAutoresizingMaskIntoConstraints = false
    addSubview(controls)
    NSLayoutConstraint.activate([
      controls.topAnchor.constraint(equalTo: topAnchor, constant: Self.buttonInset),
      controls.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.buttonInset),
    ])
  }

  private func makeButton(
    _ title: String, symbol: String, clicked: @escaping () -> Void
  ) -> PillActionButton {
    // Its white disc keeps the icon legible over any image.
    let button = PillActionButton(title: title, target: nil, action: nil)
    button.showIcon(symbol)
    button.clicked = clicked
    return button
  }

  override func mouseEntered(with event: NSEvent) {
    isPointerInside = true
    updateControls()
  }

  override func mouseExited(with event: NSEvent) {
    isPointerInside = false
    updateControls()
  }

  private func updateControls() {
    // A smaller Pin still has the menu.
    controls.isHidden = !isPointerInside || !PinLayout.hasRoomForButtons(bounds.size)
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
    add(Pin.menu, to: menu)
    menu.addItem(.separator())
    menu.addItem(.sectionHeader(title: "Opacity"))
    add(PinOpacity.allCases.map(PinAction.setOpacity), to: menu)
    menu.addItem(.separator())
    add(Pin.closingMenu, to: menu)
    return menu
  }

  private func add(_ actions: [PinAction], to menu: NSMenu) {
    for action in actions {
      let item = NSMenuItem(
        title: action.title, action: #selector(chooseAction), keyEquivalent: "")
      item.target = self
      item.representedObject = action
      item.state = action == .setOpacity(opacity) ? .on : .off
      menu.addItem(item)
    }
  }

  @objc private func chooseAction(_ item: NSMenuItem) {
    if let action = item.representedObject as? PinAction { perform(action) }
  }

  // MARK: Pointer

  /// Works on the first click, although the window never takes the keyboard. The window moves and
  /// resizes itself.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Shows the rest of an image that is taller than the Pin.
  override func scrollWheel(with event: NSEvent) {
    // A mouse wheel counts in lines, and a trackpad in points.
    let step: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 16
    scroll.move(by: -event.scrollingDeltaY * step, over: imageSize, in: bounds.size)
    needsDisplay = true
  }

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
