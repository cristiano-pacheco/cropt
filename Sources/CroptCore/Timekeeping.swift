import Foundation

/// What Cropt needs from the clock.
@MainActor
public protocol Timekeeping: AnyObject {
  /// The current moment.
  var now: Date { get }
  /// Where the user is, which decides the date and time they see on a clock.
  var timeZone: TimeZone { get }
}
