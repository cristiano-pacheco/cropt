import AppKit

extension User {
  /// Moves two fingers on the trackpad. `distance` is how far everything under them moves, with y
  /// downwards. With ⌘ in `modifiers` it zooms.
  func scroll(
    by distance: CGVector, at point: CGPoint, in window: NSWindow,
    _ modifiers: NSEvent.ModifierFlags = []
  ) async {
    step("scroll by \(distance) at \(point)")
    let gesture = Gesture(.scrollWheel, at: point, in: window, modifiers)
    gesture.distance = distance
    await perform(gesture, in: window)
  }

  /// Turns the wheel of a mouse by `lines`, with ⌘.
  func zoomWithWheel(lines: CGFloat, at point: CGPoint, in window: NSWindow) async {
    step("turn the wheel by \(lines) lines with ⌘ at \(point)")
    let gesture = Gesture(.scrollWheel, at: point, in: window, .command)
    gesture.distance = CGVector(dx: 0, dy: lines)
    gesture.isPrecise = false
    await perform(gesture, in: window)
  }

  /// Spreads two fingers on the trackpad, or brings them together when `growth` is below 0.
  func pinch(by growth: CGFloat, at point: CGPoint, in window: NSWindow) async {
    step("pinch by \(growth) at \(point)")
    let gesture = Gesture(.magnify, at: point, in: window)
    gesture.growth = growth
    await perform(gesture, in: window)
  }

  /// Taps twice with two fingers on the trackpad.
  func doubleTap(at point: CGPoint, in window: NSWindow) async {
    step("double tap with two fingers at \(point)")
    await perform(Gesture(.smartMagnify, at: point, in: window), in: window)
  }

  /// Gives it to the view under the pointer, as macOS does. `NSWindow.sendEvent` cannot be used: it
  /// takes gestures only from the window server.
  private func perform(_ gesture: Gesture, in window: NSWindow) async {
    movePointer(to: gesture.place, in: window)
    let view = unsafe window.contentView?.superview?.hitTest(gesture.locationInWindow)
    switch gesture.type {
    case .magnify: view?.magnify(with: gesture)
    case .smartMagnify: view?.smartMagnify(with: gesture)
    default: view?.scrollWheel(with: gesture)
    }
    await settle()
  }
}

/// A gesture on the trackpad. AppKit has no way to make such an event.
final class Gesture: NSEvent {
  var distance = CGVector.zero
  var growth: CGFloat = 0
  var isPrecise = true
  /// On the screen.
  let place: CGPoint
  private let kind: EventType
  private let location: CGPoint
  private let held: ModifierFlags

  /// `point` is on the screen.
  @MainActor
  init(_ kind: EventType, at point: CGPoint, in window: NSWindow, _ held: ModifierFlags = []) {
    self.kind = kind
    self.held = held
    place = point
    location = window.convertPoint(fromScreen: point)
    super.init()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("Gesture is only created in code")
  }

  override var type: EventType { kind }
  override var locationInWindow: CGPoint { location }
  override var modifierFlags: ModifierFlags { held }
  override var hasPreciseScrollingDeltas: Bool { isPrecise }
  override var scrollingDeltaX: CGFloat { distance.dx }
  override var scrollingDeltaY: CGFloat { distance.dy }
  override var magnification: CGFloat { growth }
}
