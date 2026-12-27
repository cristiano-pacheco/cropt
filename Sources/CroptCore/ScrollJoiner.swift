import CoreGraphics
import Foundation

/// Joins the frames of a Scrolling Capture into one tall image, away from the main thread.
actor ScrollJoiner {
  /// The most pixels an image can have. Each takes 4 bytes, so this is 256 MB.
  private static let mostPixels = 64 * 1024 * 1024

  private let matcher: FrameMatcher
  private let tallestImage: Int
  private let previewSize: CGSize
  private var joined: JoinedRows?
  /// The last frame that moved, which the next one is compared with.
  private var reference: ScrollFrame?
  /// The row of the joined image where `reference` starts. Negative above the start.
  private var referenceTop = 0
  private var preview: CGImage?
  private var status = ScrollingProgress.Status.joining

  /// Makes a joiner for a display with `scale` pixels per point. The image has at most
  /// `tallestImage` rows, and previews fit in `previewSize` pixels.
  init(scale: CGFloat, tallestImage: Int, previewSize: CGSize) {
    matcher = FrameMatcher(scale: max(1, Int(scale.rounded())))
    self.tallestImage = tallestImage
    self.previewSize = previewSize
  }

  /// The image so far, or `nil` before the first frame.
  var image: CGImage? { joined?.image() }

  /// Adds what is new in `frame`. A frame that cannot be joined changes only the status. Throws
  /// when macOS cannot read the frame.
  func add(_ frame: CGImage) throws -> ScrollingProgress {
    // Once full, the image is final.
    guard status != .full else { return progress }
    // Frees what macOS used for this frame now. The preview shares the memory of the joined rows,
    // which would be copied if it were still in use for the next frame.
    status = try autoreleasepool { try join(frame) }
    return progress
  }

  /// Tells that no more frames will come.
  func interrupt() -> ScrollingProgress {
    if status != .full { status = .interrupted }
    return progress
  }

  private var progress: ScrollingProgress {
    ScrollingProgress(
      status: status, width: joined?.width ?? 0, height: joined?.height ?? 0, preview: preview)
  }

  private func join(_ image: CGImage) throws -> ScrollingProgress.Status {
    guard let frame = ScrollFrame(image, colorSpace: joined?.colorSpace) else {
      throw ScreenCaptureError.failed
    }
    guard var joined, let reference else {
      return start(with: frame)
    }
    guard let movement = matcher.movement(from: reference, to: frame) else { return .lost }
    // Keeps the older reference while nothing moves. If a movement was too small to notice, the
    // next frames still show it.
    guard movement.distance != 0 else { return .joining }

    let top = referenceTop + movement.distance
    if top + frame.height > joined.height {
      guard
        let end = joined.endOfScrolledRows(
          comparedWith: frame, at: top, scrollingRows: movement.scrollingRows)
      else { return .lost }
      // Gives up the other copy first, so the rows change in place.
      self.joined = nil
      joined.replaceRows(from: end, with: frame, at: top)
      self.joined = joined
      preview = joined.preview(fitting: previewSize)
    }
    self.reference = frame
    referenceTop = top
    return joined.isFull ? .full : .joining
  }

  private func start(with frame: ScrollFrame) -> ScrollingProgress.Status {
    let limit = min(tallestImage, Self.mostPixels / max(1, frame.width))
    let joined = JoinedRows(startingWith: frame, limit: limit)
    self.joined = joined
    reference = frame
    preview = joined.preview(fitting: previewSize)
    return joined.isFull ? .full : .joining
  }
}

/// The rows joined so far.
private struct JoinedRows {
  let width: Int
  let colorSpace: CGColorSpace
  private(set) var height = 0
  private let bytesPerRow: Int
  /// The most rows there can be.
  private let limit: Int
  private var bytes: Data

  init(startingWith frame: ScrollFrame, limit: Int) {
    width = frame.width
    colorSpace = frame.colorSpace
    bytesPerRow = frame.bytesPerRow
    self.limit = limit
    // Reserves addresses, not memory: macOS gives memory only to the part in use. Growing step by
    // step would need twice the memory for a moment.
    bytes = Data(capacity: limit * frame.bytesPerRow)
    append(frame, from: 0)
  }

  var isFull: Bool { height == limit }

  /// Replaces everything from row `end` on with rows of `frame`, whose first row belongs at row
  /// `top`.
  mutating func replaceRows(from end: Int, with frame: ScrollFrame, at top: Int) {
    bytes.count = end * bytesPerRow
    height = end
    append(frame, from: end - top)
  }

  /// Finds where a fixed footer or a floating button starts, or the end when there is none.
  ///
  /// `frame` shows them further down. When everything from there on comes from `frame`, they end up
  /// only at the very end. Returns `nil` when a fixed header covers a row that `frame` should give.
  func endOfScrolledRows(
    comparedWith frame: ScrollFrame, at top: Int, scrollingRows: Range<Int>
  ) -> Int? {
    var end = height - (frame.height - scrollingRows.upperBound)
    let start = max(height - frame.height / 3, top)
    if start < height, var row = (start..<height).first(where: { isFixed($0, in: frame, at: top) })
    {
      // The round edge or the shadow of a button is too narrow or too faint to notice by itself.
      while row > start, !changedTiles(inRow: row - 1, comparedWith: frame, at: top).isEmpty {
        row -= 1
      }
      end = min(end, row)
    }
    return end >= top + scrollingRows.lowerBound ? end : nil
  }

  /// The tiles of a joined row that `frame` shows differently.
  private func changedTiles(
    inRow row: Int, comparedWith frame: ScrollFrame, at top: Int
  ) -> [(index: Int, tile: ScrollFrame.Tile)] {
    let tiles = ScrollBitmap.tiles(
      in: bytes, from: row * frame.tilesPerRow, count: frame.tilesPerRow)
    return tiles.enumerated().filter { index, tile in
      tile.differs(from: frame.tile(index, row: row - top), byMoreThan: ScrollFrame.tolerance)
    }.map { (index: $0.offset, tile: $0.element) }
  }

  /// Whether a joined row holds something that did not scroll: `frame` still shows it at the same
  /// height on screen, and shows something else where the row should be now.
  private func isFixed(_ row: Int, in frame: ScrollFrame, at top: Int) -> Bool {
    let changed = changedTiles(inRow: row, comparedWith: frame, at: top)
    // A scroll bar in `frame` also changes the row. Then the joined row is the better one.
    guard let first = changed.first, let last = changed.last,
      last.index - first.index >= frame.scrollBarTiles
    else { return false }
    // The last joined row was at the bottom of the area when it was joined.
    let rowOnScreen = row + frame.height - height
    return changed.contains {
      !$0.tile.differs(
        from: frame.tile($0.index, row: rowOnScreen),
        byMoreThan: ScrollFrame.seeThroughTolerance)
    }
  }

  private mutating func append(_ frame: ScrollFrame, from firstRow: Int) {
    let end = min(frame.height, firstRow + limit - height)
    ScrollBitmap.append(
      frame.tiles[(firstRow * frame.tilesPerRow)..<(end * frame.tilesPerRow)], to: &bytes)
    height += end - firstRow
  }

  // MARK: Images

  /// The whole image. It shares the memory of the rows, so let go of it before adding more.
  func image() -> CGImage? {
    ScrollBitmap.image(
      of: bytes, width: width, height: height, bytesPerRow: bytesPerRow, colorSpace: colorSpace)
  }

  /// Draws the end of the image as wide as `size`, so the user sees what was joined last.
  func preview(fitting size: CGSize) -> CGImage? {
    let scale = min(1, size.width / CGFloat(width))
    let rows = min(height, Int(size.height / scale))
    let end = CGRect(x: 0, y: height - rows, width: width, height: rows)
    guard let source = image()?.cropping(to: end) else { return nil }
    return ScrollBitmap.resized(
      source, width: max(1, Int(CGFloat(width) * scale)),
      height: max(1, Int(CGFloat(rows) * scale)), colorSpace: colorSpace)
  }
}
