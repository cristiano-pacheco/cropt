import Foundation

/// The Captures the user closed and can bring back: at most five, for an hour, only in memory.
///
/// Each starts with a Receipt on screen. `QuickAccess` keeps the Captures themselves.
@MainActor
final class RecentlyClosed {
  private struct Item {
    let receipt: Receipt
    var isReceiptOnScreen = true
    /// How long the Receipt stays, when `receiptTimer` started.
    var timeLeft: TimeInterval
    var timerStart: Date
    var receiptTimer: Task<Void, Never>?
    var lifetime: Task<Void, Never>?
  }

  private static let most = 5
  private static let lifetime = Duration.seconds(3600)
  private static let receiptTime: TimeInterval = 6

  private let clock: any Timekeeping
  /// Oldest first.
  private var items: [Item] = []

  /// Called after a Receipt left.
  var receiptLeft: () -> Void = {}
  /// Called with a Capture that is gone for good.
  var gone: (Thumbnail.ID) -> Void = { _ in }

  init(clock: any Timekeeping) {
    self.clock = clock
  }

  /// Newest first.
  var ids: [Thumbnail.ID] { items.reversed().map(\.receipt.id) }

  func contains(_ id: Thumbnail.ID) -> Bool { index(of: id) != nil }

  /// The Receipt on screen in the place of this Thumbnail, or `nil` when it has left.
  func receipt(of id: Thumbnail.ID) -> Receipt? {
    index(of: id).flatMap { items[$0].isReceiptOnScreen ? items[$0].receipt : nil }
  }

  func add(_ id: Thumbnail.ID, because reason: Receipt.Reason) {
    guard !contains(id) else { return }
    items.append(
      Item(
        receipt: Receipt(id: id, reason: reason), timeLeft: Self.receiptTime, timerStart: clock.now)
    )
    startReceiptTimer(of: id)
    let lifetime = Task { [weak self, clock] in
      try? await clock.wait(for: Self.lifetime)
      if !Task.isCancelled { self?.discard(id) }
    }
    if let index = index(of: id) { items[index].lifetime = lifetime }
    discardOldest()
  }

  /// Takes one out, because the user wants it back.
  func remove(_ id: Thumbnail.ID) {
    guard let index = index(of: id) else { return }
    let item = items.remove(at: index)
    item.receiptTimer?.cancel()
    item.lifetime?.cancel()
  }

  func discardAll() {
    for id in ids { discard(id) }
  }

  /// Stops the time of a Receipt while the pointer is over it.
  func hold(_ id: Thumbnail.ID, isHeld: Bool) {
    guard let index = index(of: id), items[index].isReceiptOnScreen else { return }
    if isHeld, let timer = items[index].receiptTimer {
      timer.cancel()
      items[index].receiptTimer = nil
      items[index].timeLeft -= clock.now.timeIntervalSince(items[index].timerStart)
    } else if !isHeld, items[index].receiptTimer == nil {
      startReceiptTimer(of: id)
    }
  }

  private func startReceiptTimer(of id: Thumbnail.ID) {
    guard let index = index(of: id) else { return }
    let duration = Duration.seconds(max(0, items[index].timeLeft))
    items[index].timerStart = clock.now
    items[index].receiptTimer = Task { [weak self, clock] in
      try? await clock.wait(for: duration)
      if !Task.isCancelled { self?.endReceipt(of: id) }
    }
  }

  private func endReceipt(of id: Thumbnail.ID) {
    guard let index = index(of: id) else { return }
    items[index].isReceiptOnScreen = false
    items[index].receiptTimer = nil
    discardOldest()
    receiptLeft()
  }

  /// One whose Receipt is on screen stays, because the user can still click it.
  private func discardOldest() {
    for item in items.dropLast(Self.most) where !item.isReceiptOnScreen { discard(item.receipt.id) }
  }

  private func discard(_ id: Thumbnail.ID) {
    let wasOnScreen = receipt(of: id) != nil
    remove(id)
    gone(id)
    // The pointer can hold a Receipt until the hour is over.
    if wasOnScreen { receiptLeft() }
  }

  private func index(of id: Thumbnail.ID) -> Int? {
    items.firstIndex { $0.receipt.id == id }
  }
}
