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

  /// Adds what is new in `frame`. A frame that cannot be joined changes only the status.
  func add(_ frame: CGImage) -> ScrollingProgress {
    // Once full, the image is final.
    guard status != .full else { return progress }
    // Frees what macOS used for this frame now. The preview shares the memory of the joined rows,
    // which would be copied if it were still in use for the next frame.
    status = autoreleasepool { join(frame) }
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

  private func join(_ image: CGImage) -> ScrollingProgress.Status {
    guard let frame = ScrollFrame(image, colorSpace: joined?.colorSpace) else { return .lost }
    guard var joined, let reference else {
      return start(with: frame)
    }
    guard let movement = matcher.movement(from: reference, to: frame) else { return .lost }
    // Keeps the older reference while nothing moves. If a movement was too small to notice, the
    // next frames still show it.
    guard movement != 0 else { return .joining }
    self.reference = frame
    referenceTop += movement
    guard referenceTop + frame.height > joined.height else { return .joining }

    // Gives up the other copy first, so the rows change in place.
    self.joined = nil
    joined.extend(with: frame, at: referenceTop)
    self.joined = joined
    preview = joined.preview(fitting: previewSize)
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

  /// Adds the rows of `frame` below the end. Its first row belongs at row `top`.
  mutating func extend(with frame: ScrollFrame, at top: Int) {
    let end = firstOutdatedRow(comparedWith: frame, at: top)
    bytes.count = end * bytesPerRow
    height = end
    append(frame, from: end - top)
  }

  /// Finds a fixed footer or floating button near the end, which `frame` shows further down.
  /// Everything from there on comes from `frame`, so the footer ends up only at the very end.
  private func firstOutdatedRow(comparedWith frame: ScrollFrame, at top: Int) -> Int {
    let third = frame.height / 3
    // Never looks at the top third of `frame`, where a fixed header may be.
    let start = max(height - third, top + third)
    guard start < height else { return height }
    // Where the last row joined was on screen, the same thing is there in `frame` if it is fixed.
    let distanceToBottom = frame.height - height
    return (start..<height).first {
      isFixed($0, shownAt: $0 + distanceToBottom, scrolledTo: $0 - top, in: frame)
    } ?? height
  }

  /// Whether a joined row holds something that did not scroll: `frame` still shows it at the same
  /// height, and shows something else where the row should be now.
  private func isFixed(
    _ row: Int, shownAt fixedRow: Int, scrolledTo scrolledRow: Int, in frame: ScrollFrame
  ) -> Bool {
    let tiles = tiles(ofRow: row, count: frame.tilesPerRow)
    let changed = tiles.indices.filter {
      tiles[$0].differs(
        from: frame.tile($0, row: scrolledRow), byMoreThan: ScrollFrame.tolerance)
    }
    // A scroll bar in `frame` also changes the row, but the joined row is the better one.
    guard let first = changed.first, let last = changed.last,
      last - first >= ScrollFrame.scrollBarTiles
    else { return false }
    return changed.contains {
      !tiles[$0].differs(
        from: frame.tile($0, row: fixedRow), byMoreThan: ScrollFrame.seeThroughTolerance)
    }
  }

  private func tiles(ofRow row: Int, count: Int) -> [ScrollFrame.Tile] {
    unsafe bytes.withUnsafeBytes { bytes in
      (0..<count).map { tile in
        unsafe bytes.loadUnaligned(
          fromByteOffset: row * bytesPerRow + tile * ScrollFrame.bytesPerTile,
          as: ScrollFrame.Tile.self)
      }
    }
  }

  private mutating func append(_ frame: ScrollFrame, from firstRow: Int) {
    let end = min(frame.height, firstRow + limit - height)
    unsafe frame.tiles.withUnsafeBytes { tiles in
      unsafe bytes.append(contentsOf: tiles[(firstRow * bytesPerRow)..<(end * bytesPerRow)])
    }
    height += end - firstRow
  }

  // MARK: Images

  /// The whole image. It shares the memory of the rows, so let go of it before adding more, or the
  /// rows are copied.
  func image() -> CGImage? {
    guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
    return unsafe CGImage(
      width: width, height: height, bitsPerComponent: 8,
      bitsPerPixel: 8 * ScrollFrame.bytesPerPixel, bytesPerRow: bytesPerRow, space: colorSpace,
      bitmapInfo: ScrollFrame.bitmapInfo, provider: provider, decode: nil,
      shouldInterpolate: false, intent: .defaultIntent)
  }

  /// Draws the end of the image as wide as `size`, so the user sees what was joined last.
  func preview(fitting size: CGSize) -> CGImage? {
    let scale = min(1, size.width / CGFloat(width))
    let rows = min(height, Int(size.height / scale))
    let canvasWidth = max(1, Int(CGFloat(width) * scale))
    let canvasHeight = max(1, Int(CGFloat(rows) * scale))
    let end = CGRect(x: 0, y: height - rows, width: width, height: rows)
    guard
      let source = image()?.cropping(to: end),
      let canvas = unsafe CGContext(
        data: nil, width: canvasWidth, height: canvasHeight, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: ScrollFrame.bitmapInfo.rawValue)
    else { return nil }
    canvas.interpolationQuality = .low
    canvas.draw(source, in: CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
    return canvas.makeImage()
  }
}
