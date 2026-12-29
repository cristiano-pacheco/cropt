import CoreGraphics
import CroptCore
import Foundation
import Testing

/// The Export of the Board draws each image with its Annotations at the size it has there.
@MainActor
@Suite("An annotated image at any scale in the Export of the Board")
struct BoardScaleTests {
  private static let size = CGSize(width: 240, height: 160)
  private let box = CGRect(x: 60, y: 40, width: 41, height: 23)
  /// Smaller, the same and larger. Only at 1 do the edges fall on whole pixels.
  nonisolated static let scales: [CGFloat] = [0.23, 0.61, 1, 1.7]
  nonisolated static let green = CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)

  /// A white image with `color` in `area`.
  private func page(with color: CGColor, in area: CGRect) throws -> CGImage {
    try edited(nil) {
      $0.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
      $0.fill(CGRect(origin: .zero, size: Self.size))
      $0.setFillColor(color)
      $0.fill(area)
    }
  }

  /// Draws over `image`, with y growing downwards.
  private func edited(_ image: CGImage?, _ draw: (CGContext) -> Void) throws -> CGImage {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: Int(Self.size.width), height: Int(Self.size.height), bitsPerComponent: 8,
      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let canvas = try #require(context)
    if let image { canvas.draw(image, in: CGRect(origin: .zero, size: Self.size)) }
    canvas.translateBy(x: 0, y: Self.size.height)
    canvas.scaleBy(x: 1, y: -1)
    draw(canvas)
    return try #require(canvas.makeImage())
  }

  /// Puts `image` on a Board of its own, in Free and at its own size.
  private func open(_ image: CGImage) async throws -> InMemoryCropt {
    let cropt = InMemoryCropt()
    cropt.controller.board.choose(.free)
    try await cropt.addToBoard([ImageFile(image)])
    return cropt
  }

  /// Where the only image is on the Board.
  private func frame(in cropt: InMemoryCropt) throws -> CGRect {
    try #require(cropt.controller.board.scene.pictures.first).frame
  }

  /// Draws with the tool of `key`, in pixels of the image while it has its own size.
  private func drag(_ key: String, from start: CGPoint, to end: CGPoint, in cropt: InMemoryCropt)
    throws
  {
    let (board, frame) = (cropt.controller.board, try frame(in: cropt))
    #expect(board.tools.chooseTool(withKey: key))
    board.press(at: CGPoint(x: frame.minX + start.x, y: frame.minY + start.y), zoom: 1)
    board.drag(
      to: CGPoint(x: frame.minX + end.x, y: frame.minY + end.y), zoom: 1, snaps: false)
    board.release()
  }

  private func drag(_ key: String, over area: CGRect, in cropt: InMemoryCropt) throws {
    try drag(key, from: area.origin, to: CGPoint(x: area.maxX, y: area.maxY), in: cropt)
  }

  /// Gives the image `scale` times its size, and copies the Board.
  private func copy(_ cropt: InMemoryCropt, at scale: CGFloat) async throws -> CGImage {
    let (board, old) = (cropt.controller.board, try frame(in: cropt))
    board.selectAll()
    if scale != 1 { board.resizeSelection(by: old.width * (scale - 1), at: 0) }
    // The keys give whole points.
    #expect(abs(try frame(in: cropt).width - old.width * scale) <= 0.5)
    return try await cropt.copyBoard()
  }

  /// The part of `copy` with the image, which nothing on the Board reaches beyond.
  private func image(in copy: CGImage) throws -> CGImage {
    let margin = BoardStory.margin
    return try #require(
      copy.cropping(
        to: CGRect(
          x: margin, y: margin, width: CGFloat(copy.width) - 2 * margin,
          height: CGFloat(copy.height) - 2 * margin)))
  }

  /// Adds `annotation` for a place in pixels of the image, as a tool would. The last mark drawn has
  /// to be a Filled Rectangle over `box`: it tells where the tools have which pixel.
  private func add(
    _ annotation: (CGRect) -> any Annotation, at area: CGRect, in cropt: InMemoryCropt
  ) throws {
    let tools = cropt.controller.board.tools
    let known = try #require(tools.content.annotations.last).bounds
    let scale = known.width / box.width
    let place = CGRect(
      x: known.minX + (area.minX - box.minX) * scale,
      y: known.minY + (area.minY - box.minY) * scale, width: area.width * scale,
      height: area.height * scale)
    tools.change { $0.annotations.append(annotation(place)) }
  }

  @Test("At its own size it is, pixel for pixel, the Export of the Editor")
  func sameAsEditor() async throws {
    let plain = try KnownImage.make(
      width: Int(Self.size.width), height: Int(Self.size.height), blue: 90)
    let mirrored = CGRect(x: 80, y: 30, width: 40, height: 50)
    let (start, end) = (CGPoint(x: 70, y: 120), CGPoint(x: 130, y: 90))

    let editing = InMemoryCropt(screen: InMemoryScreen(images: [1: plain]))
    await editing.capture(
      CGRect(origin: .zero, size: Self.size), on: Display(id: 1, size: Self.size, scale: 1))
    let editor = try await editing.editNewestThumbnail()
    editor.chooseTool(withKey: "a")
    editor.drag(from: start, to: end)
    editor.chooseTool(withKey: "f")
    editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
    editor.change { $0.annotations.append(MirrorAnnotation(bounds: mirrored)) }
    editor.choose(.crop)
    #expect(editor.resizeCrop(toWidth: 180))
    editor.applyCrop()
    let expected = try await editing.exportedRows(of: editor)

    let cropt = try await open(plain)
    let board = cropt.controller.board
    try drag("a", from: start, to: end, in: cropt)
    try drag("f", over: box, in: cropt)
    try add({ MirrorAnnotation(bounds: $0) }, at: mirrored, in: cropt)
    board.selectAll()
    #expect(board.tools.chooseTool(withKey: "c"))
    #expect(try #require(board.crop).resizeCrop(toWidth: 180))
    board.applyCrop()
    let rows = try await KnownImage.rows(of: image(in: cropt.copyBoard()))

    #expect(rows.count == expected.count)
    // All but the round corners.
    for (y, (row, wanted)) in zip(rows, expected).enumerated() {
      let isAtCorner = y < 10 || y >= rows.count - 10
      let columns = isAtCorner ? 10..<(wanted.count - 10) : 0..<wanted.count
      #expect(row.count == wanted.count && row[columns] == wanted[columns], "row \(y)")
    }
  }

  @Test("A Filled Rectangle hides all beneath it at every scale", arguments: scales)
  func hides(scale: CGFloat) async throws {
    var results: [[[KnownImage.Pixel]]] = []
    for color in [CGColor(gray: 0, alpha: 1), Self.green] {
      let cropt = try await open(page(with: color, in: box))
      try drag("f", over: box, in: cropt)
      results.append(try KnownImage.rows(of: await copy(cropt, at: scale)))
    }
    // The two images differ only in what is hidden, so nothing may tell them apart.
    #expect(results[0] == results[1])
  }

  @Test("A Redaction shows no more at another scale than at its own size", arguments: scales)
  func redaction(scale: CGFloat) async throws {
    let cropt = try await open(page(with: Self.green, in: box))
    try drag("b", over: box, in: cropt)
    // An image that never had the secret: the one that left Cropt, with its white corners again.
    let clean = try await edited(image(in: copy(cropt, at: 1))) {
      $0.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
      for x in [0, Self.size.width - 10] {
        for y in [0, Self.size.height - 10] { $0.fill(CGRect(x: x, y: y, width: 10, height: 10)) }
      }
    }
    let other = try await open(clean)

    #expect(
      try KnownImage.rows(of: await copy(cropt, at: scale))
        == KnownImage.rows(of: await copy(other, at: scale)))
  }

  @Test("What a crop cut leaves no trace at its edges at any scale", arguments: scales)
  func crop(scale: CGFloat) async throws {
    var results: [[[KnownImage.Pixel]]] = []
    for color in [CGColor(gray: 0, alpha: 1), Self.green] {
      let cropt = try await open(page(with: color, in: CGRect(x: 0, y: 0, width: 40, height: 160)))
      let board = cropt.controller.board
      board.selectAll()
      #expect(board.tools.chooseTool(withKey: "c"))
      #expect(try #require(board.crop).resizeCrop(toWidth: 160))  // From 40 to 200.
      board.applyCrop()
      results.append(try KnownImage.rows(of: await copy(cropt, at: scale)))
    }
    #expect(results[0] == results[1])
  }

  @Test("Annotations use all the pixels of a larger image, also above a Filled Rectangle")
  func sharp() async throws {
    let cropt = try await open(page(with: CGColor(gray: 1, alpha: 1), in: .zero))
    try drag("f", over: box, in: cropt)
    try add(
      { StampAnnotation(bounds: $0) }, at: CGRect(x: 20.5, y: 20, width: 20, height: 9), in: cropt)

    let rows = try KnownImage.rows(of: await image(in: copy(cropt, at: 2)))

    #expect(rows[50][40] == KnownImage.Pixel(red: 255, green: 255, blue: 255))
    #expect(rows[50][41] == KnownImage.Pixel(red: 255, green: 0, blue: 0))
  }
}
