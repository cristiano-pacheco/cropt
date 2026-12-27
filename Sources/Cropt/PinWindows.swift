import AppKit
import CroptCore

/// Shows each Pin in its own small window.
@MainActor
final class PinWindows: PinPresenting {
  /// Decides what happens to the Pins. Set it before anything can be pinned.
  weak var controller: AppController?

  private var panels: [Pin.ID: PinPanel] = [:]

  init() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  func show(_ pins: [Pin]) {
    let shown = Set(pins.map(\.id))
    for (id, panel) in panels where !shown.contains(id) {
      panel.close()
      panels[id] = nil
    }
    for pin in pins {
      let panel = panels[pin.id] ?? open(pin)
      panel?.show(pin.opacity)
    }
  }

  private func open(_ pin: Pin) -> PinPanel? {
    guard let controller else {
      // Stops debug builds only: `AppDelegate` sets the controller when the app starts.
      assertionFailure("Pins have no controller")
      return nil
    }
    let screen = NSScreen.screens.first { $0.displayID == pin.display.id } ?? NSScreen.main
    // Without any display, the Pin still gets a window. `displaysChanged` moves it later.
    let area = screen?.visibleFrame ?? CGRect(origin: .zero, size: pin.display.size)
    let frame = PinLayout(sizeOnScreen: pin.sizeOnScreen, in: area)
      .firstFrame(avoiding: panels.values.map(\.frame))
    let panel = PinPanel(
      showing: pin, in: frame, settings: controller.settings,
      perform: { [weak controller] in controller?.perform($0, on: pin.id) })
    panels[pin.id] = panel
    // Shows it without making Cropt the active app.
    panel.orderFrontRegardless()
    return panel
  }

  /// Brings back the Pins of a display that was unplugged.
  @objc private func displaysChanged() {
    guard let main = NSScreen.main else { return }
    for panel in panels.values {
      let isVisible = NSScreen.screens.contains { $0.visibleFrame.intersects(panel.frame) }
      if !isVisible {
        let others = panels.values.filter { $0 !== panel }.map(\.frame)
        panel.move(into: main.visibleFrame, avoiding: others)
      }
    }
  }
}

/// A floating window that never takes the keyboard, so the app in use stays in front.
private final class PinPanel: NSPanel {
  private let pinView: PinView
  private let sizeOnScreen: CGSize
  private var resize: Resize?

  /// A resize in progress.
  private struct Resize {
    let handle: PinHandle
    /// The Pin and the pointer when the drag began, in screen coordinates.
    let frame: CGRect
    let pointer: CGPoint
  }

  init(
    showing pin: Pin, in frame: CGRect, settings: AppSettings,
    perform: @escaping (PinAction) -> Void
  ) {
    pinView = PinView(pin: pin, size: frame.size, settings: settings, perform: perform)
    sizeOnScreen = pin.sizeOnScreen
    super.init(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    appearance = NSAppearance(named: .aqua)
    isReleasedWhenClosed = false
    // The view draws the image with its rounded corners.
    backgroundColor = .clear
    isOpaque = false
    // Above the windows of other apps, but below Cropt's Thumbnails and messages, which a large Pin
    // would otherwise hide.
    level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    hidesOnDeactivate = false
    animationBehavior = .none
    allowsToolTipsWhenApplicationIsInactive = true
    title = "Pin"
    contentView = pinView
    pinView.shadowChanged = { [weak self] hasShadow in
      self?.hasShadow = hasShadow
      // macOS keeps the old outline when only the corners change.
      self?.invalidateShadow()
    }
  }

  func show(_ opacity: PinOpacity) {
    pinView.opacity = opacity
  }

  /// Moves to `area` like a new Pin, but keeps the size the user chose when it fits.
  func move(into area: CGRect, avoiding others: [CGRect]) {
    let layout = PinLayout(sizeOnScreen: frame.size, in: area)
    setFrame(layout.firstFrame(avoiding: others), display: true)
  }

  // MARK: Moving and resizing

  // The view passes on the clicks that are not on a button.
  override func mouseDown(with event: NSEvent) {
    // Brings it in front of the other Pins.
    orderFrontRegardless()
    if let handle = PinHandle(at: event.locationInWindow, in: frame.size) {
      resize = Resize(handle: handle, frame: frame, pointer: NSEvent.mouseLocation)
    } else {
      performDrag(with: event)
    }
  }

  override func mouseDragged(with event: NSEvent) {
    // Not the location in the window, because the window itself moves while it is resized.
    dragHandle(to: NSEvent.mouseLocation)
  }

  override func mouseUp(with event: NSEvent) {
    resize = nil
  }

  private func dragHandle(to pointer: CGPoint) {
    guard let resize, let screen = screen ?? NSScreen.main else { return }
    let layout = PinLayout(sizeOnScreen: sizeOnScreen, in: screen.visibleFrame)
    let offset = CGVector(
      dx: pointer.x - resize.pointer.x, dy: pointer.y - resize.pointer.y)
    setFrame(layout.frame(dragging: resize.handle, of: resize.frame, by: offset), display: true)
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}
