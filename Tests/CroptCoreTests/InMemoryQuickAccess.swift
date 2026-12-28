import CroptCore

/// Stands in for the corner of the screen: remembers the Thumbnails the user sees.
@MainActor
final class InMemoryQuickAccess: QuickAccessPresenting {
  private(set) var items: [QuickAccessItem] = []
  var thumbnails: [Thumbnail] {
    items.compactMap { if case .thumbnail(let thumbnail) = $0 { thumbnail } else { nil } }
  }
  var receipts: [Receipt] {
    items.compactMap { if case .receipt(let receipt) = $0 { receipt } else { nil } }
  }
  /// The display the stack is on, or `nil` before the first Thumbnail.
  private(set) var display: Display?
  /// Where the Thumbnails go on that display.
  private(set) var layout: QuickAccessLayout?

  func show(_ items: [QuickAccessItem], on display: Display, layout: QuickAccessLayout) {
    self.items = items
    self.display = display
    self.layout = layout
  }
}
