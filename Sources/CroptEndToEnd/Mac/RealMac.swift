import AppKit

/// What the person at this Mac is using, to see that a scenario left it alone.
@MainActor
struct RealMac {
  /// Read before Cropt starts in the test.
  static let atStart = now

  static var now: RealMac {
    RealMac(
      front: NSWorkspace.shared.frontmostApplication?.processIdentifier,
      copiesOfCropt: Set(
        NSWorkspace.shared.runningApplications
          .filter { $0.localizedName == "Cropt" }.map(\.processIdentifier)))
  }

  /// The app in front.
  let front: pid_t?
  /// The Cropt that the person uses.
  let copiesOfCropt: Set<pid_t>
}
