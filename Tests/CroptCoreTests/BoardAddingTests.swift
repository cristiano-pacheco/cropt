import CoreGraphics
import CroptCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@MainActor
@Suite("Opening the Board and adding images")
struct BoardAddingTests {
  private let cropt = InMemoryCropt()

  /// An image of one shade of red.
  private func plain(_ red: CGFloat, width: Int = 100, height: Int = 90) throws -> CGImage {
    try KnownImage.make(
      width: width, height: height,
      filledWith: CGColor(srgbRed: red, green: 0, blue: 0, alpha: 1),
      in: try #require(CGColorSpace(name: CGColorSpace.sRGB)))
  }

  // MARK: The window

  @Test("The menu opens the only Board, and brings it back as it was")
  func opening() async throws {
    let item = try #require(cropt.controller.menuGroups.joined().first { $0.title == "Open Board" })
    let open = try #require(item.command)

    await cropt.controller.perform(open)
    #expect(cropt.boardWindow.isInFront)
    try await cropt.addToBoard([ImageFile(plain(1))])
    cropt.boardWindow.otherAppComesForward()
    await cropt.controller.perform(open)
    #expect(cropt.boardWindow.isInFront)

    cropt.boardWindow.closeFromTitleBar()
    await cropt.controller.perform(open)
    #expect(cropt.boardWindow.shown.count == 1)
    #expect(try await cropt.copyBoard().width == 48 + 100 + 48, "The image is still there")
  }

  @Test("Opening Cropt again brings the Board forward, but only if it is open")
  func openAgain() async {
    await cropt.controller.perform(.openAgain)
    #expect(!cropt.boardWindow.isInFront)

    await cropt.controller.perform(.openBoard)
    cropt.boardWindow.otherAppComesForward()
    await cropt.controller.perform(.openAgain)
    #expect(cropt.boardWindow.isInFront)
  }

  // MARK: Places

  /// Lets the user place images freely. New ones then keep the size they had on screen, and lie in a
  /// row.
  private func chooseFree() {
    cropt.controller.board.choose(.row)
    cropt.controller.board.choose(.free)
  }

  @Test("In Free, files chosen together lie from left to right, with the same space between them")
  func row() async throws {
    chooseFree()
    try await cropt.addToBoard([
      ImageFile(KnownImage.make(width: 100, height: 90, blue: 10)),
      ImageFile(KnownImage.make(width: 90, height: 120, blue: 20)),
      ImageFile(KnownImage.make(width: 110, height: 80, blue: 30)),
    ])

    let copy = try await cropt.copyBoard()

    // 48 around everything and 24 between two images.
    #expect(copy.width == 48 + 100 + 24 + 90 + 24 + 110 + 48)
    #expect(copy.height == 48 + 120 + 48)
    let rows = try KnownImage.rows(of: copy)
    for (left, blue) in [(48, 10), (172, 20), (286, 30)] as [(Int, UInt8)] {
      #expect(rows[48 + 40][left] == KnownImage.Pixel(red: 0, green: 40, blue: blue))
      #expect(rows[48 + 50][left + 60] == KnownImage.Pixel(red: 60, green: 50, blue: blue))
    }
  }

  @Test("In Free, later files go after the ones already there, which stay in their place")
  func later() async throws {
    chooseFree()
    try await cropt.addToBoard([ImageFile(plain(1)), ImageFile(plain(0.8))])
    let before = try await KnownImage.rows(of: cropt.copyBoard())
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 80, height: 80, blue: 7))])

    let rows = try await KnownImage.rows(of: cropt.copyBoard())

    #expect(rows[0].count == before[0].count + 24 + 80)
    #expect(rows[90].prefix(48 + 224) == before[90].prefix(48 + 224))
    #expect(rows[48 + 40][296] == KnownImage.Pixel(red: 0, green: 40, blue: 7))
  }

  // MARK: Size on screen

  @Test("Each image has the size it had on screen, whatever its pixels")
  func mixedResolutions() async throws {
    try await cropt.addToBoard([
      ImageFile(plain(1, width: 200, height: 160), pixelsPerPoint: 2),
      ImageFile(plain(0.5, width: 100, height: 80)),
    ])

    let copy = try await cropt.copyBoard()

    // Both were 100 × 80 points. The sharper one keeps all of its pixels.
    #expect(copy.width == 2 * (48 + 100 + 24 + 100 + 48))
    #expect(copy.height == 2 * (48 + 80 + 48))
    let row = try KnownImage.rows(of: copy)[2 * 88]
    #expect(row[2 * 48].red == 255 && row[2 * 147 + 1].red == 255)
    #expect(row[2 * 48].blue == 0 && row[2 * 173].blue == 0)
    #expect(row[2 * 271].blue == 0, "The other one reaches as far")
    #expect(row[2 * 275].blue > 200, "and no farther")
  }

  @Test("Every pixel of the sharpest image is in the Export", arguments: [1.0, 2.0])
  func exactPixels(pixelsPerPoint: Double) async throws {
    let image = try KnownImage.make(width: 201, height: 163, blue: 90)
    try await cropt.addToBoard([ImageFile(image, pixelsPerPoint: pixelsPerPoint)])

    let rows = try await KnownImage.rows(of: cropt.copyBoard())

    let (start, scale) = (Int(48 * pixelsPerPoint), Int(pixelsPerPoint))
    let wanted = try KnownImage.rows(of: image)
    // Without the round corners.
    for y in (11 * scale)..<(163 - 11 * scale) {
      #expect(Array(rows[start + y][start..<(start + 201)]) == wanted[y])
    }
  }

  @Test("A photo at 300 pixels per inch counts as much as its file says")
  func printResolution() async throws {
    try await cropt.addToBoard([
      ImageFile(plain(1, width: 300, height: 300), pixelsPerPoint: 300 / 72)
    ])
    // 72 × 72 points and the margins, at 300 / 72 pixels per point.
    #expect(try await cropt.copyBoard().width == 700)
  }

  @Test("The image lies as its file says it was held", arguments: [1, 3, 6, 8])
  func orientation(_ orientation: Int) async throws {
    let image = try KnownImage.make(width: 200, height: 100)
    try await cropt.addToBoard([ImageFile(image, orientation: orientation, as: .tiff)])

    let rows = try await KnownImage.rows(of: cropt.copyBoard())

    // Where the pixel in column 180 and row 20 of the file has to be, in the turned image.
    let place =
      switch orientation {
      case 3: CGPoint(x: 19, y: 79)
      case 6: CGPoint(x: 79, y: 180)
      case 8: CGPoint(x: 20, y: 19)
      default: CGPoint(x: 180, y: 20)
      }
    #expect(rows[0].count == 96 + (orientation > 4 ? 100 : 200))
    #expect(
      rows[48 + Int(place.y)][48 + Int(place.x)] == KnownImage.Pixel(red: 180, green: 20, blue: 0))
  }

  @Test("An animated file gives its first frame")
  func animation() async throws {
    var file = try ImageFile(plain(1), as: .gif)
    file.laterImages = [try plain(0), try plain(0.5)]
    try await cropt.addToBoard([file])

    let rows = try await KnownImage.rows(of: cropt.copyBoard())
    #expect(rows[0].count == 48 + 100 + 48, "One image, not three")
    #expect(rows[90][90] == KnownImage.Pixel(red: 255, green: 0, blue: 0))
  }

  @Test("Grey images and images with 16 bits keep their look")
  func unusualPixels() async throws {
    let grey = unsafe CGContext(
      data: nil, width: 90, height: 90, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
    let deep = unsafe CGContext(
      data: nil, width: 90, height: 90, bitsPerComponent: 16, bytesPerRow: 0,
      space: try #require(CGColorSpace(name: CGColorSpace.sRGB)),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    for context in [grey, deep] {
      context?.setFillColor(gray: 0, alpha: 1)
      context?.fill(CGRect(x: 0, y: 0, width: 90, height: 90))
    }
    try await cropt.addToBoard([
      ImageFile(try #require(grey?.makeImage())), ImageFile(try #require(deep?.makeImage())),
    ])

    let row = try await KnownImage.rows(of: cropt.copyBoard())[48 + 45]
    let black = KnownImage.Pixel(red: 0, green: 0, blue: 0)
    #expect(row[48 + 45] == black && row[162 + 45] == black)
  }

  // MARK: Files

  @Test("A file that cannot be read gets one message, and the others are on the Board")
  func unreadable() async throws {
    let good = try ImageFile(plain(1)).data()
    await cropt.addToBoard([
      ("one.png", good), ("notes.txt", Data("no image".utf8)), ("two.png", good),
    ])

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not add “notes.txt”"])
    #expect(try #require(cropt.user.messages.first).text.contains("The other images are on"))
    #expect(try await cropt.copyBoard().width == 48 + 100 + 24 + 100 + 48)

    cropt.imageFiles.choice = ["gone.png"]
    await cropt.controller.perform(.add)
    #expect(cropt.user.messages.last?.title == "Cropt could not add “gone.png”")
    #expect(cropt.user.messages.last?.text.contains("The other images") == false)
  }

  @Test(
    "A file that was cut off counts as one that cannot be read",
    arguments: [UTType.png, .jpeg, .heic, .tiff, .gif])
  func cutOff(_ type: UTType) async throws {
    let whole = try ImageFile(KnownImage.make(width: 200, height: 200), as: type).data()
    await cropt.addToBoard([("whole", whole), ("half", whole.prefix(whole.count / 2))])

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not add “half”"])
    #expect(cropt.controller.board.scene.pictures.count == 1)
  }

  @Test("Many files that cannot be read are named in one message")
  func manyUnreadable() async throws {
    await cropt.addToBoard((1...7).map { ("\($0).txt", Data()) })

    let message = try #require(cropt.user.messages.first)
    #expect(cropt.user.messages.count == 1)
    #expect(message.title == "Cropt could not add 7 files")
    #expect(message.text.contains("“5.txt”\nand 2 more"))
  }

  @Test("Cancelling the panel changes nothing")
  func cancelled() async {
    await cropt.addToBoard([(name: String, data: Data)]())
    #expect(cropt.user.messages.isEmpty)
    #expect(cropt.controller.board.scene.pictures.isEmpty)
  }

  @Test("Changing or deleting a file later changes nothing on the Board")
  func laterChanges() async throws {
    try await cropt.addToBoard([ImageFile(plain(1))])
    let before = try await KnownImage.rows(of: cropt.copyBoard())

    cropt.imageFiles.files["Image 1.png"] = try ImageFile(plain(0)).data()
    #expect(try await KnownImage.rows(of: cropt.copyBoard()) == before)
    cropt.imageFiles.files = [:]
    #expect(try await KnownImage.rows(of: cropt.copyBoard()) == before)
  }
}
