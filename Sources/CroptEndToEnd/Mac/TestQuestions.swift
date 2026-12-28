import CroptCore

/// The questions and messages that Cropt shows. Each stays open until the scenario answers it.
@MainActor
final class TestQuestions: MessagePresenting {
  private let application: TestApplication
  private var open: [(message: AppMessage, answer: CheckedContinuation<Bool, Never>)] = []

  init(application: TestApplication) {
    self.application = application
  }

  /// The question the user sees now, or `nil`.
  var current: AppMessage? { open.last?.message }

  func present(_ message: AppMessage) async -> Bool {
    application.hasOpenQuestion = true
    return await withCheckedContinuation { open.append((message, $0)) }
  }

  /// Clicks the button that acts, or the one that only closes the question.
  func answer(_ acts: Bool) {
    guard let question = open.popLast() else { return }
    application.hasOpenQuestion = !open.isEmpty
    question.answer.resume(returning: acts && question.message.actionTitle != nil)
  }
}

/// The question about the name of a Capture.
@MainActor
final class TestNamePrompt: NameAsking {
  /// What the user writes, or `nil` to keep the suggestion.
  var answer: String?
  private(set) var suggestions: [String] = []

  func askForName(suggesting suggestion: String) async -> String? {
    suggestions.append(suggestion)
    return answer
  }
}
