import CoreGraphics

/// The slip in the place of a Thumbnail that just left. It says what happened and offers the
/// Capture back.
public struct Receipt: Identifiable, Equatable, Sendable {
  /// Why a Thumbnail left.
  enum Reason: Sendable {
    case copied, saved, dropped, closed
  }

  /// The Thumbnail that was here. Of several, the newest.
  public var id: Thumbnail.ID { newest }
  private let newest: Thumbnail.ID
  /// The Captures that the action brings back, oldest first.
  public let captures: [Thumbnail.ID]
  /// How many Captures left, also those that cannot come back.
  let count: Int
  let reason: Reason

  init(newest: Thumbnail.ID, captures: [Thumbnail.ID], count: Int, reason: Reason) {
    self.newest = newest
    self.captures = captures
    self.count = count
    self.reason = reason
  }

  /// What happened, in one or two words.
  public var title: String {
    switch reason {
    case .copied: "Copied"
    case .saved: "Saved"
    case .dropped: "Dropped"
    case .closed: count == 1 ? "Closed" : "Closed \(count)"
    }
  }

  /// The title of the button that brings the Captures back.
  public var actionTitle: String { reason == .closed ? "Undo" : "Bring Back" }

  /// Whether the image left Cropt, which deserves a green tick.
  public var isSuccess: Bool { reason != .closed }
}

/// What has a place in Quick Access.
public enum QuickAccessItem: Identifiable, Sendable {
  /// A Capture.
  case thumbnail(Thumbnail)
  /// The slip for a Capture that just left. It keeps the place, so nothing moves under the pointer.
  case receipt(Receipt)

  /// The Thumbnail that is or was here.
  public var id: Thumbnail.ID {
    switch self {
    case .thumbnail(let thumbnail): thumbnail.id
    case .receipt(let receipt): receipt.id
    }
  }
}
