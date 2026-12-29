import CoreGraphics

/// A change of zoom the user can ask for, in the Editor and on the Board.
public enum ZoomChange: Equatable, Sendable {
  /// The next step up.
  case larger
  /// The next step down.
  case smaller
  /// Everything, in the middle of the window.
  case fit
  /// This zoom, where 1 is 100%.
  case exactly(CGFloat)
}
