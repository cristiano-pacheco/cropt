import Foundation

/// Starts Cropt again after the user stopped using it.
///
/// What macOS loads for the first window and the first Capture stays in memory until the process
/// ends. In the menu bar Cropt needs none of it, and a new process takes a fraction.
@MainActor
public final class FreshStart {
  /// Long enough that nobody is in the middle of something.
  public static let delay = Duration.seconds(300)

  private let clock: any Timekeeping
  private let mayStartAgain: () async -> Bool
  private let startAgain: () async -> Void
  private var waiting: Task<Void, Never>?

  /// `mayStartAgain` says whether the user would lose or notice anything. `startAgain` opens another
  /// Cropt and ends this one, or returns when macOS refuses.
  public init(
    clock: any Timekeeping, mayStartAgain: @escaping () async -> Bool,
    startAgain: @escaping () async -> Void
  ) {
    self.clock = clock
    self.mayStartAgain = mayStartAgain
    self.startAgain = startAgain
  }

  /// The user did something, so the time starts again. A Cropt that nobody used since its start never
  /// starts again, because it has nothing to give back.
  public func wasUsed() {
    waiting?.cancel()
    waiting = Task { [weak self, clock] in
      while !Task.isCancelled {
        try? await clock.wait(for: Self.delay)
        guard !Task.isCancelled, let self else { return }
        guard await mayStartAgain(), !Task.isCancelled else { continue }
        await startAgain()
      }
    }
  }
}
