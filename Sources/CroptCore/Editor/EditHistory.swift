import Foundation

/// The earlier and later versions of what the user edits.
struct EditHistory<Version: Sendable>: Sendable {
  private(set) var earlier: [Version] = []
  private(set) var later: [Version] = []

  /// Remembers `version` as it was before a change.
  mutating func record(_ version: Version) {
    earlier.append(version)
    later = []
  }

  /// Gives the version before `current`, or `nil` when there is none.
  mutating func undo(from current: Version) -> Version? {
    guard let previous = earlier.popLast() else { return nil }
    later.append(current)
    return previous
  }

  /// Gives the version that `undo` left, or `nil` when there is none.
  mutating func redo(from current: Version) -> Version? {
    guard let next = later.popLast() else { return nil }
    earlier.append(current)
    return next
  }
}

/// What the Editor, the crop and the Board share about the arrow keys.
enum Nudging {
  /// How long after a key the next one belongs to the same step to undo, in seconds.
  static let pause: TimeInterval = 1
}
