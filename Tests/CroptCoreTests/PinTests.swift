import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Pins")
struct PinTests {
  private static let retina = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2)
  private let disk = InMemoryTemporaryFiles()
  private let cropt: InMemoryCropt

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [
        1: try KnownImage.make(width: 100, height: 50),
        2: try KnownImage.make(width: 200, height: 100),
      ]), temporaryFiles: disk)
  }

  private func pinNewestThumbnail() async throws {
    let newest = try #require(cropt.quickAccess.thumbnails.last)
    await cropt.controller.perform(.pin, on: newest.id)
  }

  // MARK: Pinning

  @Test("Pinning shows the whole image, as large as it was on screen, on the same display")
  func pin() async throws {
    await cropt.capture(CGRect(x: 30, y: 20, width: 40, height: 10), on: Self.retina)

    try await pinNewestThumbnail()

    let pin = try #require(cropt.pins.pins.first)
    #expect(pin.sizeOnScreen == CGSize(width: 40, height: 10))
    #expect(pin.display == Self.retina)
    #expect(pin.opacity == .full)
    let rows = try KnownImage.rows(of: pin.image)
    #expect(rows.count == 20)
    #expect(rows.first?.count == 80)
    #expect(rows.first?.first == KnownImage.Pixel(red: 60, green: 40, blue: 0))
    #expect(rows.last?.last == KnownImage.Pixel(red: 139, green: 59, blue: 0))
  }

  @Test("Several Pins can be open, also of the same Capture")
  func several() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 20))
    try await pinNewestThumbnail()
    try await pinNewestThumbnail()
    await cropt.capture(CGRect(x: 0, y: 0, width: 30, height: 40))
    try await pinNewestThumbnail()

    #expect(cropt.pins.pins.map(\.image.width) == [10, 10, 30])
    #expect(Set(cropt.pins.pins.map(\.id)).count == 3)
  }

  @Test("Closing the Thumbnail waits for its Pin, which could fail")
  func closeWhilePinning() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    var thumbnailsLeft: Int?
    cropt.pins.whileShowing = { thumbnailsLeft = cropt.quickAccess.thumbnails.count }

    let pinning = Task { await cropt.controller.perform(.pin, on: id) }
    await Task.yield()
    await cropt.controller.perform(.close, on: id)
    await pinning.value

    #expect(thumbnailsLeft == 1)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.pins.pins.count == 1)
  }

  @Test("A tall image keeps every pixel, so its text stays legible when the user enlarges the Pin")
  func hugeImage() async throws {
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [
        1: try KnownImage.make(
          width: 100, height: 10_000, filledWith: CGColor(gray: 0.5, alpha: 1),
          in: try #require(CGColorSpace(name: CGColorSpace.sRGB)))
      ]))
    let tall = Display(id: 1, size: CGSize(width: 100, height: 10_000), scale: 1)
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 10_000), on: tall)

    await cropt.controller.perform(
      .pin, on: try #require(cropt.quickAccess.thumbnails.last).id)

    let pin = try #require(cropt.pins.pins.first)
    #expect(pin.image.height == 10_000)
    #expect(pin.image.width == 100)
    #expect(pin.sizeOnScreen == CGSize(width: 100, height: 10_000))
  }

  // MARK: The Thumbnail and its Pin

  @Test("Pinning keeps the Thumbnail and does not change its image")
  func keepsTheOriginal() async throws {
    await cropt.capture()
    _ = try await cropt.copyNewestThumbnail()
    let before = try #require(cropt.clipboard.png)

    try await pinNewestThumbnail()
    let pin = try #require(cropt.pins.pins.first)
    await cropt.controller.perform(.setOpacity(.lowest), on: pin.id)
    _ = try await cropt.copyNewestThumbnail()

    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(cropt.clipboard.png == before)
  }

  @Test("Closing the Thumbnail keeps its Pin, which can still be used")
  func outlivesTheThumbnail() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 20))
    try await pinNewestThumbnail()

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    await cropt.controller.perform(.close, on: thumbnail.id)

    #expect(cropt.quickAccess.thumbnails.isEmpty)
    let pin = try #require(cropt.pins.pins.first)
    #expect(try KnownImage.rows(of: pin.image).last?.last?.green == 19)
    await cropt.controller.perform(.setOpacity(.low), on: pin.id)
    #expect(cropt.pins.pins.map(\.opacity) == [.low])
  }

  // MARK: Changing and closing

  @Test("Opacity changes only that Pin")
  func opacity() async throws {
    await cropt.capture()
    try await pinNewestThumbnail()
    try await pinNewestThumbnail()

    await cropt.controller.perform(
      .setOpacity(.high), on: try #require(cropt.pins.pins.last).id)

    #expect(cropt.pins.pins.map(\.opacity) == [.full, .high])
  }

  @Test("No opacity makes a Pin too faint to find")
  func faintest() {
    #expect(PinOpacity.allCases.map(\.title) == ["100%", "80%", "60%", "40%"])
    #expect(PinOpacity.allCases.map(\.fraction) == [1, 0.8, 0.6, 0.4])
  }

  @Test("Closing a Pin frees its image and keeps the other Pins")
  func close() async throws {
    await cropt.capture()
    try await pinNewestThumbnail()
    try await pinNewestThumbnail()
    let first = try #require(cropt.pins.pins.first).id
    let second = try #require(cropt.pins.pins.last).id
    weak let image = cropt.pins.pins.first?.image
    #expect(image != nil)

    await cropt.controller.perform(.close, on: first)

    #expect(cropt.pins.pins.map(\.id) == [second])
    #expect(image == nil, "Nothing keeps the image of a closed Pin in memory")
  }

  @Test("A Pin never writes a file")
  func noFiles() async throws {
    await cropt.capture()
    try await pinNewestThumbnail()
    #expect(disk.files.isEmpty)

    await cropt.controller.perform(.close, on: try #require(cropt.pins.pins.first).id)

    #expect(disk.files.isEmpty)
  }

  // MARK: Settings

  @Test("How Pins look is kept when Cropt opens again")
  func look() {
    let store = InMemorySettings()
    let settings = InMemoryCropt(settings: store).controller.settings
    #expect(settings[.pinCornerRadius] == 8)
    #expect(settings[.pinHasShadow])
    #expect(!settings[.pinHasBorder])

    settings[.pinCornerRadius] = 0
    settings[.pinHasShadow] = false
    settings[.pinHasBorder] = true

    let reopened = InMemoryCropt(settings: store).controller.settings
    #expect(reopened[.pinCornerRadius] == 0)
    #expect(!reopened[.pinHasShadow])
    #expect(reopened[.pinHasBorder])
  }
}
