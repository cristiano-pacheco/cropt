import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Export options")
struct ExportOptionTests {
  private static let retina = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2)
  private static let standard = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1)
  private static let part = CGRect(x: 0, y: 0, width: 40, height: 20)
  private static let grey = KnownImage.Pixel(red: 153, green: 153, blue: 153)
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt
  private var settings: AppSettings { cropt.controller.settings }

  init() throws {
    screen = InMemoryScreen(images: [
      1: try KnownImage.make(width: 100, height: 50),
      2: try KnownImage.make(width: 200, height: 100, blue: 90),
    ])
    cropt = InMemoryCropt(screen: screen, temporaryFiles: disk, saveFolders: folders)
  }

  // MARK: Scale

  @Test("1x makes a Retina capture as many pixels as it had points", arguments: WayOut.allCases)
  func scale(wayOut: WayOut) async throws {
    settings[.scalesTo1x] = true
    await cropt.capture(Self.part, on: Self.retina)

    let image = try KnownImage.decode(try await wayOut.data(from: cropt, disk: disk))

    #expect(image.width == 40)
    #expect(image.height == 20)
    // Each pixel is the mean of the 2 x 2 pixels it replaces: columns 20 and 21, rows 10 and 11.
    let pixel = try KnownImage.rows(of: image)[5][10]
    #expect(isClose(pixel, KnownImage.Pixel(red: 21, green: 11, blue: 90)))
  }

  @Test("1x changes nothing in a capture that is already 1x")
  func scaleOfStandardDisplay() async throws {
    await cropt.capture(Self.part, on: Self.standard)
    let before = try await WayOut.saveThumbnail.data(from: cropt, disk: disk)
    settings[.scalesTo1x] = true

    #expect(try await WayOut.saveThumbnail.data(from: cropt, disk: disk) == before)
  }

  // MARK: Colours

  @Test("sRGB replaces the wider colours of a display", arguments: WayOut.allCases)
  func sRGB(wayOut: WayOut) async throws {
    let displayP3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
    let orange = CGColor(srgbRed: 0.8, green: 0.4, blue: 0.2, alpha: 1)
    screen.images[1] = try KnownImage.make(
      width: 100, height: 50, filledWith: orange, in: displayP3)
    await cropt.capture(Self.part, on: Self.standard)
    let before = try KnownImage.decode(
      try await WayOut.saveThumbnail.data(from: cropt, disk: disk))
    #expect(before.colorSpace?.name == CGColorSpace.displayP3)
    settings[.convertsToSRGB] = true

    let image = try KnownImage.decode(try await wayOut.data(from: cropt, disk: disk))

    #expect(image.colorSpace?.name == CGColorSpace.sRGB)
    #expect(
      isClose(
        try KnownImage.rows(of: image)[10][10], KnownImage.Pixel(red: 204, green: 102, blue: 51)))
  }

  // MARK: Border

  @Test("The border is one pixel around the image and hides none of it", arguments: WayOut.allCases)
  func border(wayOut: WayOut) async throws {
    settings[.addsBorder] = true
    await cropt.capture(Self.part, on: Self.standard)

    let image = try KnownImage.decode(try await wayOut.data(from: cropt, disk: disk))

    let rows = try KnownImage.rows(of: image)
    #expect(rows.count == 22)
    #expect(rows[0].count == 42)
    #expect((rows[0] + rows[21]).allSatisfy { $0 == Self.grey })
    #expect(rows.allSatisfy { $0[0] == Self.grey && $0[41] == Self.grey })
    #expect(rows[1][1] == KnownImage.Pixel(red: 0, green: 0, blue: 0))
    #expect(rows[20][40] == KnownImage.Pixel(red: 39, green: 19, blue: 0))
  }

  @Test("The border is drawn after scaling, so it stays one sharp pixel")
  func borderAfterScale() async throws {
    settings[.addsBorder] = true
    settings[.scalesTo1x] = true
    settings[.convertsToSRGB] = true
    await cropt.capture(Self.part, on: Self.retina)

    let rows = try KnownImage.rows(
      of: KnownImage.decode(try await WayOut.saveThumbnail.data(from: cropt, disk: disk)))

    #expect(rows.count == 22)
    #expect(rows[0].count == 42)
    #expect(rows[11][0] == Self.grey)
    #expect(isClose(rows[6][11], KnownImage.Pixel(red: 21, green: 11, blue: 90)))
  }

  @Test("A transparent image stays transparent inside its border in a PNG, and is white in a JPG")
  func borderOfTransparentImage() async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    screen.images[1] = try KnownImage.make(
      width: 100, height: 50, filledWith: CGColor(red: 0, green: 0, blue: 0, alpha: 0), in: space)
    settings[.addsBorder] = true
    await cropt.capture(Self.part, on: Self.standard)

    let png = try KnownImage.decode(
      try await WayOut.saveThumbnail.data(from: cropt, disk: disk))
    let alphas = try KnownImage.alphas(of: png)
    #expect(alphas[0].allSatisfy { $0 == 255 })
    #expect(alphas[10][10] == 0)

    settings[.imageFormat] = .jpg
    let jpg = try KnownImage.decode(
      try await WayOut.saveThumbnail.data(from: cropt, disk: disk))
    #expect(
      isClose(
        try KnownImage.rows(of: jpg)[10][10], KnownImage.Pixel(red: 255, green: 255, blue: 255)))
  }

  // MARK: What the options leave alone

  @Test("The options change only what leaves Cropt, and are not applied twice")
  func onlyOnTheWayOut() async throws {
    settings[.addsBorder] = true
    settings[.scalesTo1x] = true
    await cropt.capture(Self.part, on: Self.retina)
    let editor = try await cropt.editNewestThumbnail()
    #expect(editor.renderer.imageBounds.size == CGSize(width: 80, height: 40))
    await cropt.controller.perform(.copy, in: editor)
    await cropt.controller.perform(.close, in: editor)

    // The Thumbnail now holds what the Editor exported, and is exported again.
    let again = try KnownImage.decode(
      try await WayOut.copyThumbnail.data(from: cropt, disk: disk))
    #expect(again.width == 42)
    #expect(again.height == 22)

    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    await cropt.controller.perform(.pin, on: id)
    #expect(cropt.pins.pins.first?.image.width == 80, "A Pin does not leave Cropt")
  }

  @Test("A drag prepared before an option changed gives the image with that option")
  func changeAfterPreparing() async throws {
    await cropt.capture(Self.part, on: Self.standard)
    let editor = try await cropt.editNewestThumbnail()
    settings[.addsBorder] = true
    await cropt.controller.prepareForDragging(from: editor)
    settings[.addsBorder] = false

    let file = try #require(cropt.controller.fileForDragging(from: editor))

    #expect(try KnownImage.decode(try #require(disk.files[file])).width == 40)
  }

  @Test("Every option is off until the user turns it on, and lasts after Cropt restarts")
  func defaults() {
    let store = InMemorySettings()
    let keys: [SettingKey<Bool>] = [.scalesTo1x, .convertsToSRGB, .addsBorder]
    let first = InMemoryCropt(settings: store).controller.settings
    for key in keys {
      #expect(!first[key])
      first[key] = true
    }
    let reopened = InMemoryCropt(settings: store).controller.settings
    #expect(keys.allSatisfy { reopened[$0] })
  }

  private func isClose(_ one: KnownImage.Pixel, _ other: KnownImage.Pixel) -> Bool {
    zip([one.red, one.green, one.blue], [other.red, other.green, other.blue])
      .allSatisfy { abs(Int($0) - Int($1)) <= 3 }
  }
}
