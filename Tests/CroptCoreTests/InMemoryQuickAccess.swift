import CroptCore

/// Stands in for the corner of the screen: remembers the Thumbnails the user sees.
@MainActor
final class InMemoryQuickAccess: QuickAccessPresenting {
  private(set) var thumbnails: [Thumbnail] = []
  /// The display the stack is on, or `nil` before the first Thumbnail.
  private(set) var display: Display?
  /// Where the Thumbnails go on that display.
  private(set) var layout: QuickAccessLayout?

  func show(_ thumbnails: [Thumbnail], on display: Display, layout: QuickAccessLayout) {
    self.thumbnails = thumbnails
    self.display = display
    self.layout = layout
  }
}
