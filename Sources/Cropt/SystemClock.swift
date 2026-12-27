import CroptCore
import Foundation

/// Reads the Mac's own clock.
@MainActor
final class SystemClock: Timekeeping {
  var now: Date { Date() }
  var timeZone: TimeZone { .autoupdatingCurrent }

  func wait(for duration: Duration) async throws {
    try await Task.sleep(for: duration)
  }
}
