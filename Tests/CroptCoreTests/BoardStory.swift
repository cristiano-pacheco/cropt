import CoreGraphics
import CroptCore
import Testing

/// A Board with images of one colour each, so a test can find them in the Export.
@MainActor
struct BoardStory {
  /// The space around everything in the Export.
  static let margin: CGFloat = 48

  let cropt = InMemoryCropt()
  var board: Board { cropt.controller.board }

  /// Adds images of these sizes, in points, together. Image 0 is the first one ever added.
  func add(_ sizes: [(Int, Int)]) async throws {
    let first = cropt.imageFiles.files.count
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    try await cropt.addToBoard(
      try sizes.enumerated().map { index, size in
        ImageFile(
          try KnownImage.make(
            width: size.0, height: size.1,
            filledWith: CGColor(
              srgbRed: 0, green: 0, blue: CGFloat(Self.shade(first + index)) / 255, alpha: 1),
            in: space))
      })
  }

  /// Different for each image, and never the grey of a shadow.
  private static func shade(_ index: Int) -> UInt8 { UInt8(60 + 8 * index) }

  /// What is seen of each image in the Export, by its number. Places are in points of the Export,
  /// without the margin. An image that is not there, or that others cover, is missing.
  func places() async throws -> [Int: CGRect] {
    try await Self.places(in: cropt.copyBoard())
  }

  static func places(in copy: CGImage) throws -> [Int: CGRect] {
    var found: [Int: CGRect] = [:]
    let rows = try KnownImage.rows(of: copy)
    for (y, row) in rows.enumerated() {
      for (x, pixel) in row.enumerated() {
        guard pixel.red == 0, pixel.green == 0, pixel.blue >= 60, (pixel.blue - 60) % 8 == 0
        else { continue }
        let place = CGRect(x: CGFloat(x) - margin, y: CGFloat(y) - margin, width: 1, height: 1)
        found[Int(pixel.blue - 60) / 8, default: place] =
          found[Int(pixel.blue - 60) / 8, default: place].union(place)
      }
    }
    return found
  }

  /// The numbers of the images in rows from top to bottom, each from left to right.
  func rows() async throws -> [[Int]] {
    var rows: [(top: CGFloat, images: [Int])] = []
    for (image, place) in try await places().sorted(by: {
      ($0.value.minY, $0.value.minX) < ($1.value.minY, $1.value.minX)
    }) {
      if let last = rows.last, last.top == place.minY {
        rows[rows.count - 1].images.append(image)
      } else {
        rows.append((place.minY, [image]))
      }
    }
    return rows.map(\.images)
  }

  // MARK: The pointer

  /// Where a point of the Export is on the Board now.
  func onBoard(_ point: CGPoint) -> CGPoint {
    let page = board.scene.page
    return CGPoint(x: point.x + Self.margin + page.minX, y: point.y + Self.margin + page.minY)
  }

  /// The middle of an image, on the Board.
  func middle(of image: Int) async throws -> CGPoint {
    let place = try #require(try await places()[image])
    return onBoard(CGPoint(x: place.midX, y: place.midY))
  }

  func click(_ image: Int, extending: Bool = false) async throws {
    board.press(at: try await middle(of: image), zoom: 1, extending: extending)
    board.release()
  }

  /// Drags in a few steps, as macOS reports it.
  func drag(from start: CGPoint, to end: CGPoint, extending: Bool = false) {
    board.press(at: start, zoom: 1, extending: extending)
    move(from: start, to: end)
    board.release()
  }

  func move(from start: CGPoint, to end: CGPoint) {
    for step in 1...10 {
      let part = CGFloat(step) / 10
      board.drag(
        to: CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part),
        zoom: 1)
    }
  }

  func drag(_ image: Int, by distance: CGVector) async throws {
    let start = try await middle(of: image)
    drag(from: start, to: CGPoint(x: start.x + distance.dx, y: start.y + distance.dy))
  }
}
