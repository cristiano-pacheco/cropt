import CroptCore

/// Stands in for the windows of the Pins: remembers the Pins the user sees.
@MainActor
final class InMemoryPins: PinPresenting {
  private(set) var pins: [Pin] = []
  /// Runs when Cropt shows the Pins.
  var whileShowing: (() -> Void)?

  func show(_ pins: [Pin]) {
    self.pins = pins
    whileShowing?()
  }
}
