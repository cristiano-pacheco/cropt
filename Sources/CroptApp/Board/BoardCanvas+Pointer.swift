import AppKit

/// What the keys and the main button of the pointer do on the Board, and how the pointer looks.
extension BoardCanvas {
  override func mouseDown(with event: NSEvent) {
    if isSpaceDown { startPan(with: event) }
  }

  override func mouseDragged(with event: NSEvent) {
    if continuePan(with: event) { return }
  }

  override func mouseUp(with event: NSEvent) {
    if endPan() { return }
  }

  override func keyDown(with event: NSEvent) {
    guard event.charactersIgnoringModifiers == " " else { return super.keyDown(with: event) }
    isSpaceDown = true
    updateCursor()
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

  override func mouseMoved(with event: NSEvent) { updateCursor() }
  override func cursorUpdate(with event: NSEvent) { updateCursor() }

  func updateCursor() {
    // While something is dragged, the pointer keeps its look.
    guard panLocation == nil else { return }
    (isSpaceDown ? NSCursor.openHand : .arrow).set()
  }
}
