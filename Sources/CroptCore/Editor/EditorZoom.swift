import CoreGraphics

/// Chooses how large the Editor shows the image: how many screen pixels each image pixel gets.
///
/// All sizes are in pixels, not points. The Board has the same steps and limits, but there all of it
/// is in points (`BoardViewport`).
public enum EditorZoom {
  private static let steps: [CGFloat] = [
    0.1, 0.15, 0.25, 0.33, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8,
  ]
  /// How much each step changes a zoom smaller than all of `steps`.
  private static let smallStep: CGFloat = 1.5

  /// The enlargements to try for a small image, from large to small.
  private static let enlargements: [CGFloat] = [4, 3, 2]

  /// Shows the whole `image` in `canvas`, without enlarging it. `margin` stays free on each side.
  public static func whole(
    _ image: CGSize, in canvas: CGSize, margin: CGFloat = 0
  ) -> CGFloat {
    let room = room(in: canvas, margin: margin)
    return min(1, room.width / image.width, room.height / image.height)
  }

  /// The zoom of "Fit in Window": the whole image. One that would leave most of the canvas empty is
  /// enlarged, but only in whole steps, so its pixels stay sharp.
  public static func fitting(
    _ image: CGSize, in canvas: CGSize, margin: CGFloat = 0
  ) -> CGFloat {
    let whole = whole(image, in: canvas, margin: margin)
    let isSmall = image.width < canvas.width / 2 && image.height < canvas.height / 2
    guard whole == 1, isSmall else { return whole }
    return enlargements.first {
      image.width * $0 <= canvas.width * 0.7 && image.height * $0 <= canvas.height * 0.7
    } ?? 1
  }

  /// The zoom to start with: as `fitting`, or the full width of an image that is so tall that all
  /// of it would be only a thin line. For a very wide image, its full height.
  public static func opening(
    _ image: CGSize, in canvas: CGSize, margin: CGFloat = 0
  ) -> CGFloat {
    let whole = whole(image, in: canvas, margin: margin)
    let room = room(in: canvas, margin: margin)
    let isThin = image.width * whole < room.width / 3 || image.height * whole < room.height / 3
    guard whole < 1, isThin else { return fitting(image, in: canvas, margin: margin) }
    return min(1, max(room.width / image.width, room.height / image.height))
  }

  private static func room(in canvas: CGSize, margin: CGFloat) -> CGSize {
    CGSize(width: max(1, canvas.width - 2 * margin), height: max(1, canvas.height - 2 * margin))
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
