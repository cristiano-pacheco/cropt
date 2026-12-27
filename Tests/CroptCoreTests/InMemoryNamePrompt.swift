import CroptCore

/// Stands in for the window that asks for a name.
@MainActor
final class InMemoryNamePrompt: NameAsking {
  /// What the user types, or `nil` when the user keeps the suggestion.
  var answer: String?
  /// Runs while the question is on screen.
  var whileAsking: (() async -> Void)?
  private(set) var suggestions: [String] = []

  func askForName(suggesting suggestion: String) async -> String? {
    suggestions.append(suggestion)
    await whileAsking?()
    return answer
  }
}
