import AppKit
import CroptCore

/// Zooming and panning on the Board, with the pointer, the trackpad and the keys.
extension BoardCanvas {
  /// Changes the zoom around the middle, as the keys and the bar do. Everything glides there, so
  /// the user sees where they are.
  func zoom(_ change: ZoomChange) {
    board.zoom(change)
    showViewport(glides: true)
  }

  override func magnify(with event: NSEvent) {
    zoom(by: 1 + event.magnification, with: event)
  }

  /// A double tap with two fingers.
  override func smartMagnify(with event: NSEvent) {
    board.showImage(at: location(of: event))
    showViewport(glides: true)
  }

  override func scrollWheel(with event: NSEvent) {
    let isPrecise = event.hasPreciseScrollingDeltas
    // As in the Editor: with a mouse, ⌘ and the wheel zoom.
    if event.modifierFlags.contains(.command) {
      return zoom(by: exp(event.scrollingDeltaY * (isPrecise ? 0.005 : 0.1)), with: event)
    }
    // A wheel counts lines.
    let distance: CGFloat = isPrecise ? 1 : 12
    pan(by: CGVector(dx: event.scrollingDeltaX * distance, dy: event.scrollingDeltaY * distance))
  }

  private func zoom(by factor: CGFloat, with event: NSEvent) {
    board.zoom(.exactly(board.viewport.zoom * factor), around: location(of: event))
    showViewport()
  }

  private func pan(by distance: CGVector) {
    board.pan(by: distance)
    showViewport()
  }

  /// Where the pointer is, in this view. `Board.viewport` turns it into a place on the Board.
  func location(of event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

  // MARK: Panning with a drag

  func startPan(with event: NSEvent) {
    panLocation = location(of: event)
    NSCursor.closedHand.set()
  }

  /// Returns whether the drag pans, so it must do nothing else.
  func continuePan(with event: NSEvent) -> Bool {
    guard let last = panLocation else { return false }
    let now = location(of: event)
    panLocation = now
    pan(by: CGVector(dx: now.x - last.x, dy: now.y - last.y))
    return true
  }

  /// Returns whether the drag that ends has panned.
  func endPan() -> Bool {
    guard panLocation != nil else { return false }
    panLocation = nil
    updateCursor()
    return true
  }

  /// The middle button always pans.
  override func otherMouseDown(with event: NSEvent) { startPan(with: event) }
  override func otherMouseDragged(with event: NSEvent) { _ = continuePan(with: event) }
  override func otherMouseUp(with event: NSEvent) { _ = endPan() }
}
