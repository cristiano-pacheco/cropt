/// How the images lie on the Board. The user's choice lasts until the next one.
public enum BoardLayout: String, CaseIterable, Codable, Sendable {
  /// Side by side.
  case row
  /// One below the other.
  case column
  /// In two rows.
  case twoRows
  /// In rows that make a block.
  case grid
  /// Wherever the user puts them.
  case free

  /// Whether Cropt keeps the images in rows, where they line up and make room for each other.
  public var isTidy: Bool { self != .free }
}

/// The images in reading order: rows from top to bottom, each from left to right.
///
/// It is apart from the stacking order, which only says what covers what.
typealias BoardRows = [[BoardImage.ID]]
