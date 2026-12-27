import AppKit
import CroptCore

/// Puts a selection view over every display and waits for the user.
@MainActor
final class AreaSelectionOverlay: AreaSelecting {
  private var panels: [SelectionPanel] = []
  private var continuation: CheckedContinuation<AreaSelection?, Never>?

  init() {
    // An area chosen before the displays changed could end up somewhere else, so start over.
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  func selectArea(with aids: SelectionAids) async -> AreaSelection? {
    finish(nil)
    return await withCheckedContinuation { continuation in
      self.continuation = continuation
      open(with: aids)
    }
  }

  private func open(with aids: SelectionAids) {
    for screen in NSScreen.screens {
      guard let display = Display(screen) else { continue }
      let panel = SelectionPanel(covering: screen)
      panel.keyboardLost = { [weak self] in
        // Wait for macOS to finish moving the keyboard, perhaps to the panel of another display.
        Task { self?.keepKeyboard() }
      }
      let view = AreaSelectionView(display: display, aids: aids) { [weak self] in self?.finish($0) }
      panel.show(view, over: aids.frozenImage(of: display))
      panel.orderFrontRegardless()
      // Before the pointer moves for the first time.
      let pointer = NSEvent.mouseLocation
      if NSMouseInRect(pointer, panel.frame, false) {
        view.movePointer(to: view.convert(panel.convertPoint(fromScreen: pointer), from: nil))
      }
      panels.append(panel)
    }
    guard !panels.isEmpty else { return finish(nil) }

    keepKeyboard()
    NSCursor.crosshair.set()
  }

  /// Makes sure one panel has the keyboard, so Escape always cancels, even after the user switches
  /// to another app during the selection.
  private func keepKeyboard() {
    guard !panels.contains(where: \.isKeyWindow) else { return }
    let pointer = NSEvent.mouseLocation
    let underPointer = panels.first { NSMouseInRect(pointer, $0.frame, false) }
    (underPointer ?? panels.first)?.makeKey()
  }

  private func finish(_ selection: AreaSelection?) {
    guard let continuation else { return }
    self.continuation = nil
    let closing = panels
    panels = []
    for panel in closing { panel.end() }
    NSCursor.arrow.set()
    continuation.resume(returning: selection)
  }

  @objc private func displaysChanged() {
    finish(nil)
  }
}

/// A clear window over a whole display that takes the keyboard without activating Cropt, so the
/// app in front does not change while the user selects.
private final class SelectionPanel: NSPanel {
  /// Called when another window takes the keyboard.
  var keyboardLost: (() -> Void)?

  private var selectionView: AreaSelectionView?
  private var frozenImageView: FrozenImageView?

  init(covering screen: NSScreen) {
    super.init(
      contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    setFrame(screen.frame, display: false)
    appearance = NSAppearance(named: .aqua)
    isReleasedWhenClosed = false
    backgroundColor = .clear
    isOpaque = false
    hasShadow = false
    level = .screenSaver
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    hidesOnDeactivate = false
    ignoresMouseEvents = false
    animationBehavior = .none
  }

  /// Puts `view` over `frozenImage`, or over the display itself when there is none.
  func show(_ view: AreaSelectionView, over frozenImage: CGImage?) {
    let content = NSView(frame: view.frame)
    if let frozenImage {
      let frozenImageView = FrozenImageView(frozenImage, size: view.frame.size)
      content.addSubview(frozenImageView)
      self.frozenImageView = frozenImageView
    }
    content.addSubview(view)
    selectionView = view
    contentView = content
    makeFirstResponder(view)
  }

  /// Closes the panel and lets go of every image of the screen.
  func end() {
    orderOut(nil)
    selectionView?.close()
    frozenImageView?.close()
  }

  override var canBecomeKey: Bool { true }

  override func resignKey() {
    super.resignKey()
    keyboardLost?()
  }

  // Keeps macOS from moving the panel below the menu bar.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

extension Display {
  /// Describes a macOS screen, or returns `nil` when macOS does not say which display it is.
  fileprivate init?(_ screen: NSScreen) {
    guard let id = screen.displayID else { return nil }
    self.init(id: id, size: screen.frame.size, scale: screen.backingScaleFactor)
  }
}
