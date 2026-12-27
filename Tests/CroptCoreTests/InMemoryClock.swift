import CroptCore
import Foundation

/// Stands in for the clock: it is always the moment the test says. A Self-Timer takes no time. A
/// wait longer than a Self-Timer can be ends only when the test calls `advance`.
@MainActor
final class InMemoryClock: Timekeeping {
  /// 14:05:09 on 27 December 2026 in `timeZone`.
  var now = Date(timeIntervalSince1970: 1_798_391_109)
  /// Three hours behind Greenwich, so a test notices a name written in the wrong time zone.
  var timeZone = TimeZone(secondsFromGMT: -3 * 3600) ?? .gmt
  /// Runs during every wait.
  var whileWaiting: (() async -> Void)?
  private var longWaits: [(end: Date, continuation: CheckedContinuation<Void, Never>)] = []

  func wait(for duration: Duration) async throws {
    let seconds = TimeInterval(duration.components.seconds)
    if duration > .seconds(AppSettings.selfTimerLimits.upperBound) {
      await withCheckedContinuation { longWaits.append((now + seconds, $0)) }
      return
    }
    await whileWaiting?()
    // Like the real clock, a wait that was cancelled ends with an error.
    try Task.checkCancellation()
    now += seconds
  }

  /// Lets `seconds` pass, and lets Cropt do what it was waiting to do.
  func advance(by seconds: TimeInterval) async {
    await letCroptWork()  // A wait may be about to start.
    now += seconds
    let ended = longWaits.filter { $0.end <= now }
    longWaits.removeAll { $0.end <= now }
    for wait in ended { wait.continuation.resume() }
    await letCroptWork()
  }

  private func letCroptWork() async {
    for _ in 0..<20 { await Task.yield() }
  }
}
