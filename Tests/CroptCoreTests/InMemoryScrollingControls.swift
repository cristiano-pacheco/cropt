import CroptCore

/// Stands in for the border and the buttons shown during a Scrolling Capture, and for the user who
/// watches them.
@MainActor
final class InMemoryScrollingControls: ScrollingControlsPresenting {
  /// What the user chooses after seeing the latest progress, or `nil` to keep scrolling.
  var decide: ((ScrollingProgress) -> ScrollingChoice?)?
  /// Everything the user saw, oldest first.
  private(set) var progress: [ScrollingProgress] = []
  /// The area that has a border around it, or `nil` when nothing is shown.
  private(set) var openArea: AreaSelection?
  private var choice: ScrollingChoice?
  private var continuation: CheckedContinuation<ScrollingChoice, Never>?

  func open(around area: AreaSelection) {
    openArea = area
    progress = []
    choice = nil
  }

  func show(_ progress: ScrollingProgress) {
    self.progress.append(progress)
    if let choice = decide?(progress) { userChooses(choice) }
  }

  func userChoice() async -> ScrollingChoice {
    if let choice { return choice }
    return await withCheckedContinuation { continuation = $0 }
  }

  func close() {
    openArea = nil
    userChooses(.cancel)
  }

  /// Only the first choice counts.
  func userChooses(_ choice: ScrollingChoice) {
    guard self.choice == nil else { return }
    self.choice = choice
    continuation?.resume(returning: choice)
    continuation = nil
  }
}
