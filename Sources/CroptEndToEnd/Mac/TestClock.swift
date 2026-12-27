import CroptCore
import Foundation

/// A clock that moves only when the scenario says so.
@MainActor
final class TestClock: Timekeeping {
  /// 14:05:09 on 27 December 2026.
  private(set) var now = Date(timeIntervalSince1970: 1_798_391_109)
  let timeZone = TimeZone(secondsFromGMT: -3 * 3600) ?? .gmt
  private var waits: [UUID: (end: Date, continuation: CheckedContinuation<Void, any Error>)] = [:]

  /// The moment when the next wait ends, or `nil` when nothing waits.
  private var nextEnd: Date? { waits.values.map(\.end).min() }
  var isWaitedFor: Bool { !waits.isEmpty }

  func wait(for duration: Duration) async throws {
    let id = UUID()
    let (seconds, attoseconds) = duration.components
    let end = now + TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation {
        (continuation: CheckedContinuation<Void, any Error>) in
        if Task.isCancelled {
          continuation.resume(throwing: CancellationError())
        } else {
          waits[id] = (end, continuation)
        }
      }
    } onCancel: {
      Task { @MainActor in
        waits.removeValue(forKey: id)?.continuation.resume(throwing: CancellationError())
      }
    }
  }

  /// Moves to the end of the next wait, but not beyond `limit`. Returns whether it got there.
  func moveToNextEnd(notBeyond limit: Date) -> Bool {
    guard let end = nextEnd, end <= limit else {
      now = max(now, limit)
      return false
    }
    now = max(now, end)
    for (id, wait) in waits where wait.end <= now {
      waits[id] = nil
      wait.continuation.resume()
    }
    return true
  }
}
