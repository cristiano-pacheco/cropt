import CoreGraphics

/// Chooses how large the Editor shows the image: how many screen pixels each image pixel gets.
///
/// All sizes are in pixels, not points.
public enum EditorZoom {
  private static let steps: [CGFloat] = [
    0.1, 0.15, 0.25, 0.33, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8,
  ]
  /// How much each step changes a zoom smaller than all of `steps`.
  private static let smallStep: CGFloat = 1.5

  /// Shows the whole `image` in `window`, without enlarging it.
  public static func fitting(_ image: CGSize, in window: CGSize) -> CGFloat {
    min(1, window.width / image.width, window.height / image.height)
  }

  /// The zoom to start with: the whole image, or its full width when it is so tall that all of it
  /// would be only a thin line. For a very wide image, its full height.
  public static func opening(_ image: CGSize, in window: CGSize) -> CGFloat {
    let whole = fitting(image, in: window)
    let isThin =
      image.width * whole < window.width / 3 || image.height * whole < window.height / 3
    guard isThin else { return whole }
    return min(1, max(window.width / image.width, window.height / image.height))
  }

  /// The next larger zoom.
  public static func step(above zoom: CGFloat) -> CGFloat {
    guard zoom >= steps[0] else { return min(zoom * smallStep, steps[0]) }
    return steps.first { $0 > zoom } ?? zoom
  }

  /// The next smaller zoom.
  public static func step(below zoom: CGFloat) -> CGFloat {
    steps.last { $0 < zoom } ?? zoom / smallStep
  }

  /// Keeps `zoom` between the limits. `smallest` is the zoom that shows the whole image, which is
  /// always allowed.
  public static func limited(_ zoom: CGFloat, smallest: CGFloat) -> CGFloat {
    min(max(zoom, min(smallest, steps[0])), steps[steps.count - 1])
  }
}
