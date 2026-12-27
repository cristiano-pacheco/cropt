/// The earlier and later versions of what the user edits.
struct EditHistory: Sendable {
  private(set) var earlier: [EditorContent] = []
  private(set) var later: [EditorContent] = []

  /// Remembers `content` as it was before a change.
  mutating func record(_ content: EditorContent) {
    earlier.append(content)
    later = []
  }

  /// Gives the version before `current`, or `nil` when there is none.
  mutating func undo(from current: EditorContent) -> EditorContent? {
    guard let previous = earlier.popLast() else { return nil }
    later.append(current)
    return previous
  }

  /// Gives the version that `undo` left, or `nil` when there is none.
  mutating func redo(from current: EditorContent) -> EditorContent? {
    guard let next = later.popLast() else { return nil }
    earlier.append(current)
    return next
  }
}
