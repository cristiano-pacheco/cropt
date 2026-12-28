import AppKit

/// Tells views where the pointer is, through their tracking areas.
///
/// macOS does this from the real pointer, which a test must not use.
@MainActor
struct Hover {
  private struct Place {
    weak var view: NSView?
    let area: NSTrackingArea

    var responder: NSResponder? { area.owner as? NSResponder }
  }

  private var inside: [Place] = []

  /// `old` is the window under the pointer until now, and `last` where the pointer was. The window
  /// may have appeared there after the pointer. Then its areas are told only when it leaves.
  mutating func move(
    to point: CGPoint, over window: NSWindow, from last: CGPoint, in old: NSWindow?,
    time: TimeInterval
  ) {
    let now = places(at: point, in: window)
    if let old {
      inside += places(at: last, in: old).filter { place in
        !inside.contains { $0.area === place.area }
      }
    }
    func event(_ type: NSEvent.EventType, _ place: Place) -> NSEvent? {
      guard let number = unsafe place.view?.window?.windowNumber else { return nil }
      let location = window.convertPoint(fromScreen: point)
      if type == .mouseMoved {
        return NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: [], timestamp: time, windowNumber: number,
          context: nil, eventNumber: 0, clickCount: 0, pressure: 0)
      }
      return unsafe NSEvent.enterExitEvent(
        with: type, location: location, modifierFlags: [], timestamp: time, windowNumber: number,
        context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)
    }

    defer { QuietMac.areaOfEvent = nil }
    for place in inside where !now.contains(where: { $0.area === place.area }) {
      if place.area.options.contains(.mouseEnteredAndExited), let event = event(.mouseExited, place)
      {
        QuietMac.areaOfEvent = place.area
        place.responder?.mouseExited(with: event)
      }
    }
    for place in now {
      let isNew = !inside.contains { $0.area === place.area }
      let options = place.area.options
      QuietMac.areaOfEvent = place.area
      if isNew, options.contains(.mouseEnteredAndExited), let event = event(.mouseEntered, place) {
        place.responder?.mouseEntered(with: event)
      }
      if isNew, options.contains(.cursorUpdate), let event = event(.cursorUpdate, place) {
        place.responder?.cursorUpdate(with: event)
      }
      if options.contains(.mouseMoved), let event = event(.mouseMoved, place) {
        place.responder?.mouseMoved(with: event)
      }
    }
    inside = now
  }

  private func places(at point: CGPoint, in window: NSWindow) -> [Place] {
    window.allViews.flatMap { view in
      view.updatedTrackingAreas.filter { isActive($0, in: window) }
        .filter { contains(point, $0, of: view, in: window) }
        .map { Place(view: view, area: $0) }
    }
  }

  private func isActive(_ area: NSTrackingArea, in window: NSWindow) -> Bool {
    let options = area.options
    if options.contains(.activeAlways) { return true }
    if options.contains(.activeInActiveApp) { return NSApp.isActive }
    return window.isKeyWindow
  }

  private func contains(
    _ point: CGPoint, _ area: NSTrackingArea, of view: NSView, in window: NSWindow
  ) -> Bool {
    guard !view.isHiddenOrHasHiddenAncestor else { return false }
    let visible = view.visibleRect
    let rect = area.options.contains(.inVisibleRect) ? visible : area.rect.intersection(visible)
    return view.convert(rect, to: nil).contains(window.convertPoint(fromScreen: point))
  }
}

extension NSView {
  fileprivate var updatedTrackingAreas: [NSTrackingArea] {
    updateTrackingAreas()
    return trackingAreas
  }
}
