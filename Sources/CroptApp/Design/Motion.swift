import QuartzCore

/// How long things take to move and fade, and whether they move at all.
struct Motion {
  let duration: TimeInterval
  let timing: CAMediaTimingFunctionName
  /// Whether something changes its place or size, which Reduce Motion does not allow.
  var moves = false

  static let thumbnailAppears = Self(duration: 0.18, timing: .easeOut, moves: true)
  static let hoverLayerAppears = Self(duration: 0.12, timing: .easeOut)
  static let hoverLayerLeaves = Self(duration: 0.1, timing: .easeOut)
  static let thumbnailToReceipt = Self(duration: 0.16, timing: .easeInEaseOut)
  static let stackClosesGap = Self(duration: 0.2, timing: .easeInEaseOut, moves: true)
  /// An image goes to its place on the Board, or the others make room for it.
  static let boardMakesRoom = Self(duration: 0.28, timing: .easeOut, moves: true)
  static let cropZoom = Self(duration: 0.2, timing: .easeInEaseOut, moves: true)
  /// The Board glides to another zoom that the user chose.
  static let boardZoom = Self(duration: 0.28, timing: .easeOut, moves: true)

  /// How far a Thumbnail travels when it appears, in points.
  static let thumbnailTravel: CGFloat = 8

  /// The same without movement when `options` ask for that: a short fade.
  func following(_ options: DisplayOptions) -> Self {
    guard options.reducesMotion else { return self }
    return Self(duration: min(duration, 0.1), timing: timing)
  }
}
