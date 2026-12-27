/// What Cropt needs to ask the user what to call a Capture.
@MainActor
public protocol NameAsking: AnyObject {
  /// Asks for a name without an extension, and waits for the answer. Returns `nil` when the user
  /// chooses to keep `suggestion`.
  func askForName(suggesting suggestion: String) async -> String?
}
