/// The keys held during a drag on the image.
public struct DragModifiers: OptionSet, Sendable {
  /// One bit for each key.
  public let rawValue: Int

  /// Makes a set from its bits.
  public init(rawValue: Int) { self.rawValue = rawValue }

  /// ⇧ keeps proportions.
  public static let shift = Self(rawValue: 1 << 0)
  /// ⌘ turns snapping off.
  public static let command = Self(rawValue: 1 << 1)
}
