import CoreGraphics

/// Works out crops of one image. Every result covers whole pixels, has at least one, and never
/// leaves the image.
struct CropGeometry {
  let image: CGSize
  /// The proportions to keep, or `nil`.
  let ratio: CGFloat?

  /// Moves `crop` as a whole.
  func moving(_ crop: CGRect, by distance: CGVector) -> CGRect {
    placed(
      crop.size, at: CGPoint(x: crop.minX + distance.dx, y: crop.minY + distance.dy))
  }

  /// Resizes `crop` so that `handle` follows the pointer to `point`. What is opposite the handle
  /// stays where it is.
  func resizing(_ crop: CGRect, with handle: BoxHandle, to point: CGPoint) -> CGRect {
    let anchor = CGPoint(
      x: crop.midX - handle.horizontal * crop.width / 2,
      y: crop.midY - handle.vertical * crop.height / 2)
    let x = min(max(point.x, 0), image.width).rounded()
    let y = min(max(point.y, 0), image.height).rounded()

    guard let ratio else {
      return freeRect(
        x: handle.horizontal == 0 ? (crop.minX, crop.maxX) : (anchor.x, x),
        y: handle.vertical == 0 ? (crop.minY, crop.maxY) : (anchor.y, y))
    }

    let horizontal = Side(anchor: anchor.x, pointer: x, handle: handle.horizontal, image.width)
    let vertical = Side(anchor: anchor.y, pointer: y, handle: handle.vertical, image.height)
    // The pointer is rarely exactly at the ratio, so the longer way decides.
    let wanted = max(horizontal.length, vertical.length * ratio)
    let size = size(ofWidth: min(wanted, horizontal.room, vertical.room * ratio))
    return placed(
      size, at: CGPoint(x: horizontal.start(of: size.width), y: vertical.start(of: size.height)))
  }

  /// Gives `crop` the ratio, around the same centre and with the same area where that fits.
  /// Keeping the area lets the user try several ratios without the crop getting smaller each time.
  func fitting(_ crop: CGRect) -> CGRect {
    guard let ratio else { return crop }
    let wanted = (crop.width * crop.height * ratio).squareRoot()
    let size = size(ofWidth: min(wanted, image.width, image.height * ratio))
    return centered(size, on: crop)
  }

  /// The largest crop, with the ratio when there is one.
  var largestSize: CGSize {
    guard let ratio else { return image }
    return size(ofWidth: min(image.width, image.height * ratio))
  }

  /// Gives `crop` exactly this width, around the same centre. With a ratio the height follows.
  func resizing(_ crop: CGRect, toWidth width: CGFloat) -> CGRect {
    let size = ratio == nil ? CGSize(width: width, height: crop.height) : size(ofWidth: width)
    return centered(size, on: crop)
  }

  /// Gives `crop` exactly this height, around the same centre. With a ratio the width follows.
  func resizing(_ crop: CGRect, toHeight height: CGFloat) -> CGRect {
    guard let ratio else {
      return centered(CGSize(width: crop.width, height: height), on: crop)
    }
    return centered(size(ofWidth: height * ratio), on: crop)
  }

  /// Moves the right and bottom edges of `crop`, but not past the others.
  func resizing(_ crop: CGRect, by distance: CGVector) -> CGRect {
    // With a ratio one side decides, so the other one asks for nothing.
    let x =
      ratio != nil && distance.dx == 0 ? crop.minX : max(crop.minX + 1, crop.maxX + distance.dx)
    let y =
      ratio != nil && distance.dy == 0 ? crop.minY : max(crop.minY + 1, crop.maxY + distance.dy)
    return resizing(crop, with: .bottomRight, to: CGPoint(x: x, y: y))
  }

  private func centered(_ size: CGSize, on crop: CGRect) -> CGRect {
    placed(size, at: CGPoint(x: crop.midX - size.width / 2, y: crop.midY - size.height / 2))
  }

  /// One direction of a resize that keeps the ratio.
  private struct Side {
    let anchor: CGFloat
    /// How long the pointer asks this side to be. An edge asks nothing of the other direction.
    let length: CGFloat
    /// How long this side can be before it leaves the image.
    let room: CGFloat
    /// -1 when the crop is before the anchor, 1 when it is after, and 0 when it is around it.
    private let direction: CGFloat

    init(anchor: CGFloat, pointer: CGFloat, handle: CGFloat, _ imageLength: CGFloat) {
      self.anchor = anchor
      guard handle != 0 else {
        length = 0
        direction = 0
        // Where the image ends on one side, `placed` lets the crop grow to the other.
        room = imageLength
        return
      }
      length = abs(pointer - anchor)
      // The pointer may cross to the other side of the anchor.
      direction = pointer == anchor ? handle : (pointer > anchor ? 1 : -1)
      room = direction > 0 ? imageLength - anchor : anchor
    }

    func start(of length: CGFloat) -> CGFloat {
      anchor + (direction - 1) / 2 * length
    }
  }

  private func freeRect(x: (CGFloat, CGFloat), y: (CGFloat, CGFloat)) -> CGRect {
    let size = CGSize(width: max(1, abs(x.0 - x.1)), height: max(1, abs(y.0 - y.1)))
    return placed(size, at: CGPoint(x: min(x.0, x.1), y: min(y.0, y.1)))
  }

  private func size(ofWidth width: CGFloat) -> CGSize {
    let height = ratio.map { width / $0 } ?? width
    return CGSize(
      width: min(max(1, width.rounded()), image.width),
      height: min(max(1, height.rounded()), image.height))
  }

  private func placed(_ size: CGSize, at origin: CGPoint) -> CGRect {
    CGRect(
      x: min(max(0, origin.x.rounded()), image.width - size.width),
      y: min(max(0, origin.y.rounded()), image.height - size.height),
      width: size.width, height: size.height)
  }
}
