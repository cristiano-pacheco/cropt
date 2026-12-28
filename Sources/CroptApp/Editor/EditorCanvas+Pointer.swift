import AppKit
import CroptCore

/// What the pointer does on the image, and how it looks there.
extension EditorCanvas {
  override func mouseDown(with event: NSEvent) {
    let point = location(of: event)
    defer { showTextView() }
    if isSpaceDown { return startPan(with: event) }
    if applyCrop(with: event) { return }
    if event.clickCount == 2, editor.tool == .select,
      editor.editText(at: imagePoint(at: point), tolerance: toleranceInPixels)
    {
      return
    }
    if editor.press(at: imagePoint(at: point), tolerance: toleranceInPixels) {
      press = .tool
      if editor.isCropping { updateCropCursor(at: imagePoint(at: point)) }
    } else {
      startPan(with: event)
    }
  }

  private func startPan(with event: NSEvent) {
    press = .pan(from: event.locationInWindow)
    NSCursor.closedHand.set()
  }

  override func mouseDragged(with event: NSEvent) {
    switch press {
    case .tool:
      // Lets a drag reach parts of a tall image that are not visible yet.
      autoscroll(with: event)
      dragLocation = event.locationInWindow
      editor.drag(
        to: imagePoint(at: location(of: event)), with: DragModifiers(event.modifierFlags))
    case .pan(let last):
      let now = event.locationInWindow
      scroll(
        CGPoint(x: visibleRect.minX - (now.x - last.x), y: visibleRect.minY + (now.y - last.y)))
      press = .pan(from: now)
    case nil:
      break
    }
  }

  /// A key can change what a drag does while the pointer rests.
  override func flagsChanged(with event: NSEvent) {
    super.flagsChanged(with: event)
    guard case .tool = press, let dragLocation else { return }
    editor.drag(
      to: imagePoint(at: convert(dragLocation, from: nil)),
      with: DragModifiers(event.modifierFlags))
  }

  override func rightMouseDown(with event: NSEvent) {
    if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
  }

  /// What can be done with the mark under the pointer. It is selected, so the user sees which one.
  override func menu(for event: NSEvent) -> NSMenu? {
    guard press == nil,
      editor.select(at: imagePoint(at: location(of: event)), tolerance: toleranceInPixels)
    else { return nil }
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ title: String, _ action: Selector, isEnabled: Bool = true) {
      let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      item.target = self
      item.isEnabled = isEnabled
    }
    add("Duplicate", #selector(duplicateSelection))
    menu.addItem(.separator())
    add("Bring to Front", #selector(bringToFront), isEnabled: !editor.isSelectionInFront)
    add("Send to Back", #selector(sendToBack), isEnabled: !editor.isSelectionAtBack)
    menu.addItem(.separator())
    add("Delete", #selector(deleteSelection))
    return menu
  }

  @objc private func duplicateSelection() { editor.duplicateSelection() }
  @objc private func bringToFront() { editor.bringSelectionToFront() }
  @objc private func sendToBack() { editor.sendSelectionToBack() }
  @objc private func deleteSelection() { editor.deleteSelection() }

  override func mouseUp(with event: NSEvent) {
    if case .tool = press { editor.release() }
    press = nil
    dragLocation = nil
    showTextView()  // A click with the text tool starts the typing.
    updateCursor(at: location(of: event))
  }

  override func mouseMoved(with event: NSEvent) {
    updateCursor(at: location(of: event))
  }

  override func cursorUpdate(with event: NSEvent) {
    updateCursor(at: location(of: event))
  }

  private func updateCursor(at point: CGPoint) {
    if isSpaceDown { return NSCursor.openHand.set() }
    if let textView, textView.frame.contains(point) { return NSCursor.iBeam.set() }
    let point = imagePoint(at: point)
    guard editor.tool != .crop else { return updateCropCursor(at: point) }
    switch editor.annotationPart(at: point, tolerance: toleranceInPixels) {
    case .handle(.box(let handle)):
      NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
    case .handle(.point), .handle(.middle), .body:
      NSCursor.pointingHand.set()
    case nil where editor.tool == .select:
      NSCursor.openHand.set()
    case nil:
      NSCursor.crosshair.set()
    }
  }

  override func magnify(with event: NSEvent) {
    setZoom(viewState.zoom * (1 + event.magnification), around: location(of: event))
  }

  override func scrollWheel(with event: NSEvent) {
    // With a mouse, ⌘ and the wheel zoom.
    guard event.modifierFlags.contains(.command) else { return super.scrollWheel(with: event) }
    let speed: CGFloat = event.hasPreciseScrollingDeltas ? 0.005 : 0.1
    setZoom(
      viewState.zoom * exp(event.scrollingDeltaY * speed), around: location(of: event))
  }
}
