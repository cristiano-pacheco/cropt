import CoreGraphics
import CroptCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@MainActor
@Suite("Copying and saving the Board")
struct BoardSharingTests {
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let cropt: InMemoryCropt
  private var settings: AppSettings { cropt.controller.settings }

  init() {
    cropt = InMemoryCropt(temporaryFiles: disk, saveFolders: folders)
  }

  private func dark(width: Int = 100, height: Int = 90) throws -> CGImage {
    try KnownImage.make(
      width: width, height: height, filledWith: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1),
      in: try #require(CGColorSpace(name: CGColorSpace.sRGB)))
  }

  private var savedNames: [String] {
    folders.files.keys.map { String($0.split(separator: "/").last ?? "") }.sorted()
  }

  // MARK: Look

  @Test("The image lies on white, with round corners, a soft shadow and an even margin")
  func look() async throws {
    try await cropt.addToBoard([ImageFile(dark())])

    let rows = try await KnownImage.rows(of: cropt.copyBoard())

    let white = KnownImage.Pixel(red: 255, green: 255, blue: 255)
    let (width, height) = (rows[0].count, rows.count)
    #expect(width == 196 && height == 186)
    for (x, y) in [(0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1), (98, 10)] {
      #expect(rows[y][x] == white, "at \(x), \(y)")
    }
    // Each edge of the image is as far from the edge of the page.
    for (x, y) in [(48, 93), (147, 93), (98, 48), (98, 137)] {
      #expect(rows[y][x].red == 0, "the edge at \(x), \(y)")
    }
    // The corner is cut, and the image is there 10 points further in.
    for (x, y) in [(48, 48), (147, 48), (48, 137), (147, 137)] {
      #expect(rows[y][x].red > 150, "the corner at \(x), \(y)")
    }
    #expect(rows[58][58].red == 0)
    // The shadow lies a little below, and gets weaker with the distance.
    let below = [139, 144, 150, 160].map { rows[$0][98].red }
    #expect(below == below.sorted() && below[0] < 230 && below[3] > 250)
    #expect(rows[46][98].red > rows[139][98].red)
  }

  @Test("The image has the same look at 2x, twice as large")
  func lookAtTwoPixelsPerPoint() async throws {
    try await cropt.addToBoard([ImageFile(dark(width: 200, height: 180), pixelsPerPoint: 2)])
    let sharp = try await KnownImage.rows(of: cropt.copyBoard())
    let other = InMemoryCropt()
    try await other.addToBoard([ImageFile(dark())])
    let plain = try await KnownImage.rows(of: other.copyBoard())

    // The shadow and its place do not depend on the resolution.
    for (x, y) in [(98, 144), (98, 150), (98, 44), (152, 100), (43, 93)] {
      let difference = Int(sharp[2 * y][2 * x].red) - Int(plain[y][x].red)
      #expect(abs(difference) <= 4, "at \(x), \(y)")
    }
  }

  @Test("A small image does not lose its corners")
  func smallImage() async throws {
    try await cropt.addToBoard([ImageFile(dark(width: 16, height: 16))])
    let rows = try await KnownImage.rows(of: cropt.copyBoard())
    #expect(rows[49][49].red < 60)
  }

  @Test("Transparent parts of an image are white")
  func transparency() async throws {
    let clear = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    try await cropt.addToBoard([
      ImageFile(KnownImage.make(width: 90, height: 90, filledWith: clear, in: space))
    ])
    let rows = try await KnownImage.rows(of: cropt.copyBoard())
    #expect(rows[93][93] == KnownImage.Pixel(red: 255, green: 255, blue: 255))
  }

  @Test("Images with different colour profiles keep their colours")
  func colourProfiles() async throws {
    let wide = try #require(CGColorSpace(name: CGColorSpace.displayP3))
    let narrow = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
    settings[.convertsToSRGB] = true
    try await cropt.addToBoard([
      ImageFile(KnownImage.make(width: 90, height: 90, filledWith: red, in: wide)),
      ImageFile(KnownImage.make(width: 90, height: 90, filledWith: red, in: narrow)),
    ])
    let row = try await KnownImage.rows(of: cropt.copyBoard())[93]
    for pixel in [row[93], row[207]] {
      #expect(pixel.red >= 252 && pixel.green <= 4 && pixel.blue <= 4)
    }
  }

  // MARK: Privacy

  @Test("Nothing that a file says besides its pixels is in the Export")
  func metadata() async throws {
    let secret = "Ana Souza 555-0100"
    var file = try ImageFile(dark(), as: .jpeg)
    file.properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifUserComment: secret]
    file.properties[kCGImagePropertyTIFFDictionary] = [
      kCGImagePropertyTIFFArtist: secret, kCGImagePropertyTIFFModel: secret,
    ]
    file.properties[kCGImagePropertyGPSDictionary] = [
      kCGImagePropertyGPSLatitude: 38.7, kCGImagePropertyGPSLatitudeRef: "N",
    ]
    #expect(try file.data().range(of: Data(secret.utf8)) != nil, "The file has it")
    try await cropt.addToBoard([file])

    for format in ImageFormat.allCases {
      settings[.imageFormat] = format
      folders.files = [:]
      await cropt.controller.perform(.save)
      _ = try await cropt.copyBoard()
      for data in [folders.files.values.first, cropt.clipboard.png] {
        let data = try #require(data)
        #expect(data.range(of: Data(secret.utf8)) == nil)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        #expect(facts[kCGImagePropertyGPSDictionary] == nil)
      }
    }
  }

  // MARK: Settings and names

  @Test("The file is named after the time of the Export, not of an earlier one")
  func fileName() async throws {
    try await cropt.addToBoard([ImageFile(dark())])
    await cropt.controller.perform(.save)
    cropt.clock.now += 3600
    await cropt.controller.perform(.save)

    #expect(
      savedNames == [
        "Cropt 2026-12-27 at 14.05.09.png", "Cropt 2026-12-27 at 15.05.09.png",
      ])
    #expect(folders.timesAskedToChoose == 1)
  }

  @Test("Format, scale, border, suffix and the form of a copy follow the settings")
  func exportSettings() async throws {
    try await cropt.addToBoard([ImageFile(dark(width: 200, height: 180), pixelsPerPoint: 2)])
    settings[.fileNamePattern] = "story"
    settings[.addsRetinaSuffix] = true
    await cropt.controller.perform(.save)
    settings[.imageFormat] = .jpg
    settings[.scalesTo1x] = true
    settings[.addsBorder] = true
    settings[.copyMode] = .imageAndFile
    await cropt.controller.perform(.save)
    await cropt.controller.perform(.copy)

    #expect(savedNames == ["story.jpg", "story@2x.png"])
    let file = try #require(folders.files["/Users/me/Desktop/story.jpg"])
    #expect(try KnownImage.decode(file).width == 196 + 2)
    #expect(try KnownImage.decode(#require(cropt.clipboard.png)).width == 196 + 2)
    #expect(cropt.clipboard.file?.lastPathComponent == "story.jpg")
  }

  @Test("A copied file is deleted once the clipboard has the next copy")
  func copiedFiles() async throws {
    settings[.copyMode] = .file
    try await cropt.addToBoard([ImageFile(dark())])
    await cropt.controller.perform(.copy)
    let first = try #require(cropt.clipboard.file)
    cropt.clock.now += 60
    await cropt.controller.perform(.copy)

    #expect(disk.files[first] == nil)
    #expect(disk.files.count == 1)
  }

  // MARK: The Board stays

  @Test(
    "The Board stays open after a copy and a save, and its button says that it worked",
    arguments: [BoardAction.copy, .save])
  func staysOpen(_ action: BoardAction) async throws {
    settings[.closesAfterExport] = true
    await cropt.controller.perform(.openBoard)
    try await cropt.addToBoard([ImageFile(dark())])

    await cropt.controller.perform(action)

    #expect(cropt.boardWindow.isInFront)
    #expect(cropt.controller.board.scene.pictures.count == 1)
    #expect(cropt.controller.board.confirmed == action)
    #expect(cropt.controller.board.runningAction == nil)
  }

  @Test("An empty Board is neither copied nor saved")
  func empty() async {
    await cropt.controller.perform(BoardAction.copy)
    await cropt.controller.perform(BoardAction.save)
    #expect(cropt.clipboard.png == nil && folders.files.isEmpty && cropt.user.messages.isEmpty)
  }

  @Test("A second click during a slow save writes no second file")
  func impatientSave() async throws {
    try await cropt.addToBoard([ImageFile(dark())])
    folders.whileWriting = { [cropt, folders] in
      folders.whileWriting = nil
      await cropt.controller.perform(.save)
    }
    await cropt.controller.perform(.save)
    #expect(folders.files.count == 1)
  }

  // MARK: Failures

  @Test(
    "A result that is too large gives a message, and nothing smaller leaves",
    arguments: [BoardAction.copy, .save])
  func tooLarge(_ action: BoardAction) async throws {
    // A tiny scan at 300 pixels per inch makes the whole Export that sharp.
    try await cropt.addToBoard([
      ImageFile(dark(width: 10, height: 10), pixelsPerPoint: 300 / 72),
      ImageFile(dark(width: 2400, height: 2400)),
    ])
    await cropt.controller.perform(action)

    #expect(cropt.user.messages.map(\.title) == ["The Board is too large for one image"])
    #expect(try #require(cropt.user.messages.first).text.contains("fewer or smaller images"))
    #expect(cropt.clipboard.png == nil && folders.files.isEmpty)
    #expect(cropt.controller.board.confirmed == nil)
    #expect(cropt.controller.board.scene.pictures.count == 2)
  }

  @Test("A result longer than a JPG can be gives the same message")
  func tooLong() async throws {
    try await cropt.addToBoard([
      ImageFile(dark(width: 40_000, height: 2)), ImageFile(dark(width: 30_000, height: 2)),
    ])
    await cropt.controller.perform(.save)
    #expect(cropt.user.messages.map(\.title) == ["The Board is too large for one image"])
  }

  @Test("When a copy or a save fails, the message is about the Board")
  func failures() async throws {
    try await cropt.addToBoard([ImageFile(dark())])
    cropt.clipboard.refusesWrites = true
    folders.isFull = true
    await cropt.controller.perform(.copy)
    await cropt.controller.perform(.save)
    #expect(
      cropt.user.messages.map(\.title) == [
        "Cropt could not copy the Board", "Cropt could not save the Board",
      ])
    #expect(cropt.controller.board.confirmed == nil)
  }
}
