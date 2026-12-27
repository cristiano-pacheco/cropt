import CroptCore

/// Stands in for the Self-Timer on screen, and for the user who watches it.
@MainActor
final class InMemorySelfTimer: SelfTimerPresenting {
  /// Every number the user saw, oldest first.
  private(set) var numbers: [Int] = []
  /// The display it is on, or `nil` when nothing is shown.
  private(set) var display: Display?
  private var cancel: (() -> Void)?

  func open(on display: Display, secondsLeft: Int, cancel: @escaping () -> Void) {
    self.display = display
    self.cancel = cancel
    numbers = [secondsLeft]
  }

  func show(secondsLeft: Int) {
    numbers.append(secondsLeft)
  }

  func close() {
    display = nil
    cancel = nil
  }

  /// Presses Escape or clicks the Self-Timer.
  func userCancels() {
    cancel?()
  }
}
