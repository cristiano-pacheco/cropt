import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Dragging a Thumbnail and its temporary file")
struct TemporaryFileTests {
  private let disk = InMemoryTemporaryFiles()
  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(screen: screen, temporaryFiles: disk)
  }

  @Test("Dragging gives the whole image as a PNG file")
  func drag() async throws {
    await cropt.capture(CGRect(x: 30, y: 20, width: 40, height: 10))
    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)

    let file = try #require(cropt.controller.fileForDragging(thumbnail.id))

    #expect(file.pathExtension == "png")
    let rows = try KnownImage.rows(of: KnownImage.decode(png: try #require(disk.files[file])))
    #expect(rows.count == 10)
    #expect(rows.first?.count == 40)
    #expect(rows.first?.first == KnownImage.Pixel(red: 30, green: 20, blue: 0))
    #expect(rows.last?.last == KnownImage.Pixel(red: 69, green: 29, blue: 0))
    #expect(cropt.quickAccess.thumbnails.count == 1, "Dragging keeps the Thumbnail")
  }

  @Test("Nothing is written to disk until the user drags")
  func writesOnlyWhenNeeded() async throws {
    await cropt.capture()
    _ = try await cropt.copyNewestThumbnail()

    #expect(disk.files.isEmpty)
  }

  @Test("Closing a Thumbnail deletes its file and keeps the files of the others")
  func closeDeletesTheFile() async throws {
    await cropt.capture()
    await cropt.capture()
    let first = try #require(cropt.quickAccess.thumbnails.first)
    let second = try #require(cropt.quickAccess.thumbnails.last)
    _ = try #require(cropt.controller.fileForDragging(first.id))
    let kept = try #require(cropt.controller.fileForDragging(second.id))
    #expect(disk.files.count == 2)

    await cropt.controller.perform(.close, on: first.id)

    #expect(Array(disk.files.keys) == [kept])
    #expect(cropt.controller.fileForDragging(first.id) == nil)
  }

  @Test("Opening Cropt again deletes what a forced quit left behind")
  func cleanAfterForcedQuit() async throws {
    await cropt.capture()
    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    _ = try #require(cropt.controller.fileForDragging(thumbnail.id))
    #expect(!disk.files.isEmpty)

    // A forced quit runs no code, so the next Cropt simply finds the same disk.
    let reopened = InMemoryCropt(screen: screen, temporaryFiles: disk)
    await reopened.controller.start()

    #expect(disk.files.isEmpty)
    #expect(reopened.user.messages.isEmpty)
  }

  @Test("Quitting deletes the files of open Thumbnails")
  func cleanWhenQuitting() async throws {
    await cropt.capture()
    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    _ = try #require(cropt.controller.fileForDragging(thumbnail.id))

    cropt.controller.stop()

    #expect(disk.files.isEmpty)
  }

  // MARK: Failures

  @Test("The user is told when the file for dragging cannot be written", .timeLimit(.minutes(1)))
  func failedWrite() async throws {
    await cropt.capture()
    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    disk.refusesWrites = true

    #expect(cropt.controller.fileForDragging(thumbnail.id) == nil)

    // A drag cannot wait for the user, so the message comes right after it.
    while cropt.user.messages.isEmpty { await Task.yield() }
    #expect(cropt.user.messages.map(\.title) == ["Cropt could not prepare the image for dragging"])
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("The user is told when a temporary file cannot be deleted")
  func failedRemoval() async throws {
    await cropt.capture()
    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    _ = try #require(cropt.controller.fileForDragging(thumbnail.id))
    disk.refusesRemovals = true

    await cropt.controller.perform(.close, on: thumbnail.id)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.user.messages.map(\.title) == ["Cropt could not delete a temporary image"])

    let reopened = InMemoryCropt(screen: screen, temporaryFiles: disk)
    await reopened.controller.start()
    #expect(reopened.user.messages.map(\.title) == ["Cropt could not delete a temporary image"])
  }
}
