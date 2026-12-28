import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Quick Access")
struct QuickAccessTests {
  private static let retina = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2)
  private let cropt: InMemoryCropt

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [
        1: try KnownImage.make(width: 100, height: 50),
        2: try KnownImage.make(width: 200, height: 100),
      ]))
  }

  // MARK: Stacking

  @Test("Captures in a row stack up, with the newest last")
  func stack() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 20))
    await cropt.capture(CGRect(x: 0, y: 0, width: 30, height: 40))
    await cropt.capture(CGRect(x: 0, y: 0, width: 50, height: 10))

    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [10, 30, 50])
    #expect(Set(cropt.quickAccess.thumbnails.map(\.id)).count == 3)
  }

  @Test("The stack is on the display of the newest capture")
  func followsTheCapture() async {
    await cropt.capture()
    #expect(cropt.quickAccess.display?.id == 1)

    await cropt.capture(on: Self.retina)

    #expect(cropt.quickAccess.display == Self.retina)
    #expect(cropt.quickAccess.thumbnails.count == 2)
  }

  @Test("The Thumbnail knows how large the Capture was on screen")
  func sizeOnScreen() async {
    await cropt.capture(CGRect(x: 0, y: 0, width: 30, height: 20))
    await cropt.capture(CGRect(x: 0, y: 0, width: 30, height: 20), on: Self.retina)

    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [30, 60])
    let size = CGSize(width: 30, height: 20)
    #expect(cropt.quickAccess.thumbnails.map(\.sizeOnScreen) == [size, size])
  }

  // MARK: Copying

  @Test("A capture reaches the clipboard only when the user copies it")
  func copyIsAnAction() async throws {
    await cropt.capture()
    #expect(cropt.clipboard.png == nil)

    _ = try await cropt.copyNewestThumbnail()

    #expect(
      cropt.quickAccess.thumbnails.count == 1, "The user chose that copying keeps the Thumbnail")
  }

  @Test("Copying gives the capture of that Thumbnail, not of another one")
  func copyOlder() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 20))
    await cropt.capture(CGRect(x: 0, y: 0, width: 30, height: 40))

    let oldest = try #require(cropt.quickAccess.thumbnails.first)
    await cropt.controller.perform(.copy, on: oldest.id)

    let image = try KnownImage.decode(try #require(cropt.clipboard.png))
    #expect(image.width == 10)
    #expect(image.height == 20)
  }

  @Test("The user is told when the clipboard refuses the image, and keeps the Thumbnail")
  func failedCopy() async throws {
    cropt.clipboard.refusesWrites = true
    await cropt.capture()

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    await cropt.controller.perform(.copy, on: thumbnail.id)

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not copy the capture"])
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: Closing

  @Test("Closing takes that Capture away and keeps the others")
  func close() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 20))
    await cropt.capture(CGRect(x: 0, y: 0, width: 30, height: 40))
    let oldest = try #require(cropt.quickAccess.thumbnails.first)

    await cropt.controller.perform(.close, on: oldest.id)

    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [30])
    await cropt.controller.perform(.copy, on: oldest.id)
    #expect(cropt.clipboard.png == nil, "A closed Capture cannot be copied any more")
  }

  @Test("Closing the newest Thumbnail leaves the stack on its display")
  func closeKeepsTheDisplay() async throws {
    await cropt.capture()
    await cropt.capture(on: Self.retina)

    let newest = try #require(cropt.quickAccess.thumbnails.last)
    await cropt.controller.perform(.close, on: newest.id)

    #expect(cropt.quickAccess.display == Self.retina)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: Buttons

  @Test("Each Thumbnail offers Copy, Edit, Save, Pin and Close")
  func buttons() async throws {
    await cropt.capture()

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.buttons.map(\.title) == ["Copy", "Edit", "Save", "Pin", "Close"])
    #expect(thumbnail.buttons.map(\.action) == [.copy, .edit, .save, .pin, .close])
  }

  @Test("Every button has its own icon, and a saved Thumbnail changes the one of Save")
  func icons() async throws {
    await cropt.capture()
    let before = try #require(cropt.quickAccess.thumbnails.first).buttons.map(\.symbol)
    #expect(Set(before).count == before.count)

    try await cropt.saveNewestThumbnail()

    let after = try #require(cropt.quickAccess.thumbnails.first).buttons.map(\.symbol)
    #expect(zip(before, after).map { $0 != $1 } == [false, false, true, false, false])
  }

  @Test("Only the Thumbnail that was saved says so")
  func saved() async throws {
    await cropt.capture()
    await cropt.capture()

    try await cropt.saveNewestThumbnail()

    let titles = cropt.quickAccess.thumbnails.map { $0.buttons.map(\.title) }
    #expect(
      titles == [
        ["Copy", "Edit", "Save", "Pin", "Close"], ["Copy", "Edit", "Saved", "Pin", "Close"],
      ])
  }

  @Test("A Thumbnail that could not be saved does not say it was")
  func notSaved() async throws {
    cropt.saveFolders.isFull = true
    await cropt.capture()

    try await cropt.saveNewestThumbnail()

    #expect(
      cropt.quickAccess.thumbnails.first?.buttons.map(\.title) == [
        "Copy", "Edit", "Save", "Pin", "Close",
      ])
  }
}
