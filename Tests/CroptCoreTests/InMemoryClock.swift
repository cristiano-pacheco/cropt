import CroptCore
import Foundation

/// Stands in for the clock: it is always the moment the test says.
@MainActor
final class InMemoryClock: Timekeeping {
  /// 14:05:09 on 27 December 2026 in `timeZone`.
  var now = Date(timeIntervalSince1970: 1_798_391_109)
  /// Three hours behind Greenwich, so a test notices a name written in the wrong time zone.
  var timeZone = TimeZone(secondsFromGMT: -3 * 3600) ?? .gmt
}
