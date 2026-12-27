/// What Cropt needs to show while a Self-Timer runs: the seconds left, and a way to cancel.
///
/// It may not take the keyboard from the app in use or close an open menu, because the user is
/// preparing what the Capture will show. A click on it and Escape both cancel.
@MainActor
public protocol SelfTimerPresenting: AnyObject {
  /// Shows a new Self-Timer on `display`, and calls `cancel` when the user cancels it.
  func open(on display: Display, secondsLeft: Int, cancel: @escaping () -> Void)
  /// Replaces the number of seconds left.
  func show(secondsLeft: Int)
  /// Takes it off the screen. Escape goes to the app in use again.
  func close()
}

extension SettingKey where Value == Int {
  /// How long a Self-Timer waits, inside `AppSettings.selfTimerLimits`.
  public static var selfTimerSeconds: Self { Self("selfTimerSeconds", default: 5) }
}

extension AppSettings {
  /// The shortest and the longest Self-Timer, in seconds.
  public static let selfTimerLimits = 1...60
}

/// One Self-Timer, from the first second to the last.
@MainActor
struct SelfTimer {
  private let seconds: Int
  private let clock: any Timekeeping
  private let presenter: any SelfTimerPresenting

  /// Prepares a Self-Timer. A number outside the limits becomes the nearest one inside.
  init(seconds: Int, clock: any Timekeeping, presenter: any SelfTimerPresenting) {
    let limits = AppSettings.selfTimerLimits
    self.seconds = min(max(seconds, limits.lowerBound), limits.upperBound)
    self.clock = clock
    self.presenter = presenter
  }

  /// Counts down on `display`. Returns whether it reached the end, or `false` when the user
  /// cancelled it. It is off the screen when this returns.
  func run(on display: Display) async -> Bool {
    let counting = Task {
      for secondsLeft in stride(from: seconds, to: 0, by: -1) {
        // `open` already shows the first number.
        if secondsLeft < seconds { presenter.show(secondsLeft: secondsLeft) }
        try await clock.wait(for: .seconds(1))
      }
    }
    presenter.open(on: display, secondsLeft: seconds) { counting.cancel() }
    defer { presenter.close() }
    do {
      try await counting.value
      // The user can still cancel between the last second and this line.
      return !counting.isCancelled
    } catch {
      // The only error is that the wait was cancelled.
      return false
    }
  }
}
