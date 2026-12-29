import AppKit
import CroptCore

/// What the main and right buttons and the keys do on the Board, and how the pointer looks.
/// `BoardCanvas+Zoom` has what zooms and pans.
extension BoardCanvas {
  // MARK: Pointer

  override func mouseDown(with event: NSEvent) {
    unsafe window?.makeFirstResponder(self)
    // With Control it is a right click.
    if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
    if isSpaceDown { return startPan(with: event) }
    if pressCrop(with: event) { return boardChanged() }
    // A press can end the typing, or start it.
    defer { showTyping() }
    let point = boardPoint(of: event)
    let zoom = board.viewport.zoom
    if event.clickCount == 2, board.tools.tool == .select, board.editText(at: point, zoom: zoom) {
      return
    }
    board.press(at: point, zoom: zoom, extending: event.modifierFlags.contains(.shift))
  }

  override func mouseDragged(with event: NSEvent) {
    if continuePan(with: event) { return }
    dragLocation = location(of: event)
    followPointer(with: event.modifierFlags)
    if dragLink == nil, board.isDragging {
      dragLink = displayLink(target: self, selector: #selector(scrollAtEdge))
      dragLink?.add(to: .main, forMode: .common)
    }
  }

  @objc private func scrollAtEdge(_ link: CADisplayLink) {
    guard board.isDragging, let dragLocation else { return endScrollAtEdge() }
    if board.scrollAtEdge(with: dragLocation, for: link.targetTimestamp - link.timestamp) {
      showViewport()
      followPointer(with: NSEvent.modifierFlags)
    }
  }

  private func endScrollAtEdge() {
    dragLink?.invalidate()
    dragLink = nil
  }

  /// ⌘, ⇧ and ⌥ take effect while the pointer rests.
  override func flagsChanged(with event: NSEvent) {
    if board.isDragging { followPointer(with: event.modifierFlags) }
    super.flagsChanged(with: event)
  }

  private func followPointer(with flags: NSEvent.ModifierFlags) {
    guard let dragLocation else { return }
    if dragCrop(to: dragLocation, with: flags) { return boardChanged() }
    let viewport = board.viewport
    let isCaught = board.drag(
      to: viewport.boardPoint(at: dragLocation), zoom: viewport.zoom,
      visible: bounds.applying(viewport.transform.inverted()), snaps: !flags.contains(.command),
      with: DragModifiers(flags))
    if isCaught {
      // A trackpad gives a small tap when the others make room, or an image snaps to something.
      NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .drawCompleted)
    }
    boardChanged()
  }

  override func mouseUp(with event: NSEvent) {
    dragLocation = nil
    endScrollAtEdge()
    // Also when the middle button panned meanwhile, or the drag would never end.
    _ = endPan()
    if let crop = board.crop { crop.release() } else { board.release() }
    showTyping()  // A click with the text tool starts the typing.
    updateHover(with: event)
  }

  override func mouseMoved(with event: NSEvent) {
    updateHover(with: event)
  }
  override func cursorUpdate(with event: NSEvent) { updateCursor() }
  override func mouseEntered(with event: NSEvent) { updateHover(with: event) }
  override func mouseExited(with event: NSEvent) {
    hovered = nil
    hoveredCorner = nil
    hoveredPart = nil
    isPointerInside = false
    updateCursor()
  }

  private func updateHover(with event: NSEvent) {
    let isInside = bounds.contains(location(of: event))
    isPointerInside = isInside
    let point = boardPoint(of: event)
    hoveredCorner = isInside ? board.corner(at: point, zoom: board.viewport.zoom) : nil
    hoveredPart = isInside ? board.annotationPart(at: point, zoom: board.viewport.zoom) : nil
    let isFree = isInside && hoveredCorner == nil && hoveredPart == nil
    hovered = isFree ? board.image(at: point) : nil
    updateCursor()
  }

  func updateCursor() {
    // While something is dragged, the pointer keeps its look.
    guard panLocation == nil, !board.isDragging else { return }
    if isSpaceDown {
      NSCursor.openHand.set()
    } else if board.crop != nil, let window = unsafe window {
      if isPointerInside {
        updateCropCursor(at: convert(window.mouseLocationOutsideOfEventStream, from: nil))
      } else {
        NSCursor.arrow.set()
      }
    } else if isPointerOverTyping {
      NSCursor.iBeam.set()
    } else if let hoveredCorner {
      NSCursor.frameResize(position: hoveredCorner.cursorPosition, directions: .all).set()
    } else if case .handle(.box(let handle)) = hoveredPart {
      NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
    } else if hoveredPart != nil {
      NSCursor.pointingHand.set()
    } else if board.tools.tool != .select, !board.summary.isEmpty, isPointerInside {
      NSCursor.crosshair.set()
    } else {
      NSCursor.arrow.set()
    }
  }

  /// Whether the pointer is over the text being written.
  private var isPointerOverTyping: Bool {
    guard isPointerInside, let text = typing.view, let window = unsafe window else { return false }
    return text.frame.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
  }

  // MARK: Menu

  override func rightMouseDown(with event: NSEvent) {
    if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
  }

  /// What can be done with the Annotation or the image under the pointer. It is selected, so the
  /// user sees which one.
  override func menu(for event: NSEvent) -> NSMenu? {
    guard !board.isDragging, board.crop == nil else { return nil }
    let point = boardPoint(of: event)
    defer { showTyping() }
    if board.selectAnnotation(at: point, zoom: board.viewport.zoom) { return makeMenu() }
    guard let image = board.image(at: point) else { return nil }
    if !board.selection.contains(image) { board.select(image) }
    return makeMenu()
  }

  /// What can be done with the selected images, or the selected Annotation.
  func makeMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ title: String, _ action: Selector, help: String? = nil, isEnabled: Bool = true) {
      let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      item.target = self
      item.toolTip = help
      item.isEnabled = isEnabled
    }
    let summary = board.summary
    add("Duplicate", #selector(duplicateSelection))
    menu.addItem(.separator())
    if !board.corners.isEmpty {
      add("Larger", #selector(makeLarger), help: "Make the image larger (+)")
      add("Smaller", #selector(makeSmaller), help: "Make the image smaller (-)")
      menu.addItem(.separator())
    }
    if summary.canStack {
      add("Bring to Front", #selector(bringToFront), isEnabled: !summary.isSelectionInFront)
      add("Send to Back", #selector(sendToBack), isEnabled: !summary.isSelectionAtBack)
      menu.addItem(.separator())
    }
    add("Delete", #selector(deleteSelection))
    return menu
  }

  @objc private func duplicateSelection() { board.duplicateSelection() }
  @objc private func makeLarger() { resize(by: Self.resizeStep) }
  @objc private func makeSmaller() { resize(by: -Self.resizeStep) }
  @objc private func bringToFront() { board.bringSelectionToFront() }
  @objc private func sendToBack() { board.sendSelectionToBack() }
  @objc private func deleteSelection() { board.deleteSelection() }

  // MARK: Keyboard

  /// How much wider a key makes an image, in points of the Board.
  private static let resizeStep: CGFloat = 10

  private func resize(by distance: CGFloat) {
    board.resizeSelection(by: distance, at: ProcessInfo.processInfo.systemUptime)
  }

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      isSpaceDown = true
      return updateCursor()
    }
    if let direction = event.arrowDirection { return pressArrow(direction, with: event) }
    // Turns Escape, Tab and Delete into commands, and letters into text.
    interpretKeyEvents([event])
  }

  override func keyUp(with event: NSEvent) {
    guard event.charactersIgnoringModifiers == " " else { return super.keyUp(with: event) }
    isSpaceDown = false
    updateCursor()
  }

  override func resignFirstResponder() -> Bool {
    isSpaceDown = false
    return super.resignFirstResponder()
  }

  /// Moves the selected images. Without any, or with ⌥, it selects the next one instead, so each
  /// image can be reached without a pointer.
  private func pressArrow(_ direction: CGVector, with event: NSEvent) {
    let step = event.arrowStep
    let distance = CGVector(dx: direction.dx * step, dy: direction.dy * step)
    if let crop = board.crop {
      // As in the Editor: ⌥ moves only the right and bottom edges.
      return crop.nudgeCrop(
        by: distance,
        resizing: event.modifierFlags.contains(.option), at: event.timestamp)
    }
    if event.modifierFlags.contains(.option) || !board.summary.hasSelection {
      return board.selectNext(forward: direction.dx + direction.dy > 0)
    }
    board.nudgeSelection(by: distance, at: event.timestamp)
  }

  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(cancelOperation): board.stepBack()
    case #selector(insertNewline) where board.crop != nil: board.applyCrop()
    case #selector(insertNewline):
      if board.tools.editSelectedText() { showTyping() }
    case #selector(deleteBackward), #selector(deleteForward): board.deleteSelection()
    // From the images to the bars, for whoever uses no pointer.
    case #selector(insertTab): unsafe window?.selectNextKeyView(self)
    case #selector(insertBacktab): unsafe window?.selectPreviousKeyView(self)
    default: break
    }
  }

  override func insertText(_ insertString: Any) {
    switch insertString as? String {
    case "]": board.bringSelectionToFront()
    case "[": board.sendSelectionToBack()
    // The first is the same key without ⇧.
    case "=", "+": resize(by: Self.resizeStep)
    case "-": resize(by: -Self.resizeStep)
    case let key?:
      if !board.summary.isEmpty, board.tools.chooseTool(withKey: key) { boardChanged() }
    case nil: break
    }
  }
}

extension NSEvent {
  /// Where an arrow key points, with `y` downwards, or `nil` for another key.
  fileprivate var arrowDirection: CGVector? {
    switch specialKey {
    case .leftArrow: CGVector(dx: -1, dy: 0)
    case .rightArrow: CGVector(dx: 1, dy: 0)
    case .upArrow: CGVector(dx: 0, dy: -1)
    case .downArrow: CGVector(dx: 0, dy: 1)
    default: nil
    }
  }
}
