import CroptCore
import Foundation

/// Reads the Mac's own clock.
@MainActor
final class SystemClock: Timekeeping {
  var now: Date { Date() }
  var timeZone: TimeZone { .autoupdatingCurrent }
}
