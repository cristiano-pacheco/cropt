import CroptCore

/// Stands in for the corner of the screen: remembers the Thumbnails the user sees.
@MainActor
final class InMemoryQuickAccess: QuickAccessPresenting {
  private(set) var thumbnails: [Thumbnail] = []
  /// The display the stack is on, or `nil` before the first Thumbnail.
  private(set) var display: Display?

  func show(_ thumbnails: [Thumbnail], on display: Display) {
    self.thumbnails = thumbnails
    self.display = display
  }
}
