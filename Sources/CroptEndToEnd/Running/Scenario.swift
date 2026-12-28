import Foundation

/// Something a person does with Cropt, from the start of the app until it quits.
///
/// Each one runs in a process of its own. docs/end-to-end.md says how to write one.
struct Scenario: Sendable {
  enum Focus: Sendable {
    /// Nobody at this Mac notices the run. See `QuietMac`.
    case quiet
    /// Windows show and take the keyboard, as they do for the user. Only for what the quiet mode
    /// cannot prove, because nobody can use the Mac meanwhile.
    case real
  }

  /// One short sentence. It is also how `scripts/e2e.sh` finds the scenario.
  let name: String
  let focus: Focus
  /// What is on the display at the start, when the scenario takes pictures of Cropt.
  let example: ExampleScreen?
  /// Whether it runs only when somebody gives a part of its name, because it checks nothing new.
  let isOnlyByName: Bool
  /// How long it may take, in seconds. A film draws the whole screen for every frame.
  var limit: TimeInterval { isOnlyByName ? 60 : 20 }
  let body: @MainActor @Sendable (User) async throws -> Void

  init(
    _ name: String, focus: Focus = .quiet, showing example: ExampleScreen? = nil,
    onlyByName isOnlyByName: Bool = false,
    body: @escaping @MainActor @Sendable (User) async throws -> Void
  ) {
    self.name = name
    self.focus = focus
    self.example = example
    self.isOnlyByName = isOnlyByName
    self.body = body
  }

  /// The name of the folder for what a failure leaves.
  var folderName: String {
    let letters = name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
    return String(letters).replacing(/-+/, with: "-")
  }
}
