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
    board.press(at: boardPoint(of: event), extending: event.modifierFlags.contains(.shift))
    boardChanged()
  }

  override func mouseDragged(with event: NSEvent) {
    if continuePan(with: event) { return }
    if board.drag(to: boardPoint(of: event), zoom: board.viewport.zoom) {
      // A trackpad gives a small tap when the others make room.
      NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .drawCompleted)
    }
    boardChanged()
  }

  override func mouseUp(with event: NSEvent) {
    // Also when the middle button panned meanwhile, or the drag would never end.
    _ = endPan()
    board.release()
    boardChanged()
    updateHover(with: event)
  }

  override func mouseMoved(with event: NSEvent) {
    updateHover(with: event)
    updateCursor()
  }
  override func cursorUpdate(with event: NSEvent) { updateCursor() }
  override func mouseEntered(with event: NSEvent) { updateHover(with: event) }
  override func mouseExited(with event: NSEvent) { hovered = nil }

  private func updateHover(with event: NSEvent) {
    let isInside = bounds.contains(convert(event.locationInWindow, from: nil))
    hovered = isInside ? board.image(at: boardPoint(of: event)) : nil
  }

  func updateCursor() {
    // While something is dragged, the pointer keeps its look.
    guard panLocation == nil else { return }
    (isSpaceDown ? NSCursor.openHand : .arrow).set()
  }

  // MARK: Menu

  override func rightMouseDown(with event: NSEvent) {
    if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
  }

  /// What can be done with the image under the pointer. It is selected, so the user sees which one.
  override func menu(for event: NSEvent) -> NSMenu? {
    guard !board.isDragging, let image = board.image(at: boardPoint(of: event)) else { return nil }
    if !board.selection.contains(image) { board.select(image) }
    return makeMenu()
  }

  /// What can be done with the selected images.
  func makeMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ title: String, _ action: Selector, isEnabled: Bool = true) {
      let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      item.target = self
      item.isEnabled = isEnabled
    }
    let summary = board.summary
    add("Duplicate", #selector(duplicateSelection))
    menu.addItem(.separator())
    if summary.canStack {
      add("Bring to Front", #selector(bringToFront), isEnabled: !summary.isSelectionInFront)
      add("Send to Back", #selector(sendToBack), isEnabled: !summary.isSelectionAtBack)
      menu.addItem(.separator())
    }
    add("Delete", #selector(deleteSelection))
    return menu
  }

  @objc private func duplicateSelection() { board.duplicateSelection() }
  @objc private func bringToFront() { board.bringSelectionToFront() }
  @objc private func sendToBack() { board.sendSelectionToBack() }
  @objc private func deleteSelection() { board.deleteSelection() }

  // MARK: Keyboard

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
    if event.modifierFlags.contains(.option) || !board.summary.hasSelection {
      return board.selectNext(forward: direction.dx + direction.dy > 0)
    }
    let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
    board.nudgeSelection(
      by: CGVector(dx: direction.dx * step, dy: direction.dy * step), at: event.timestamp)
  }

  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(cancelOperation): board.stepBack()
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
    default: break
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
