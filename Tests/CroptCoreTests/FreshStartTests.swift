import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Starting again when nobody uses Cropt", .timeLimit(.minutes(1)))
struct FreshStartTests {
  private let cropt: InMemoryCropt
  private var controller: AppController { cropt.controller }

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)]),
      closesAfterExport: true)
  }

  private var newest: Thumbnail.ID {
    get throws { try #require(cropt.quickAccess.thumbnails.last?.id) }
  }

  @Test("It is at rest before the first use")
  func unused() async {
    #expect(await controller.isAtRest())
  }

  @Test("A Capture keeps it going until Recently Closed lets go of it")
  func capture() async throws {
    await cropt.capture()
    #expect(await !controller.isAtRest())
    await controller.perform(.close, on: try newest)
    #expect(await !controller.isAtRest(), "The user can still bring it back")
    await cropt.clock.advance(by: 3601)
    #expect(await controller.isAtRest())
  }

  @Test("A Pin keeps it going")
  func pin() async throws {
    await cropt.capture()
    await controller.perform(.pin, on: try newest)
    await controller.perform(.close, on: try newest)
    await cropt.clock.advance(by: 3601)
    #expect(await !controller.isAtRest())
  }

  @Test("The Board keeps it going, also when only undo brings its images back")
  func board() async throws {
    try await cropt.addToBoard([ImageFile(try KnownImage.make(width: 20, height: 10))])
    #expect(await !controller.isAtRest())
    controller.board.clear()
    #expect(await !controller.isAtRest())
  }

  @Test("A file that another app may still read keeps it going")
  func droppedFile() async throws {
    await cropt.capture()
    let id = try newest
    _ = try #require(controller.fileForDragging(id))
    await controller.fileWasDropped(id)
    await controller.perform(.clearRecentlyClosed)
    #expect(await !controller.isAtRest())
    await cropt.clock.advance(by: 601)
    #expect(await controller.isAtRest())
  }

  @Test("It starts again only after five minutes without use, and only when it may")
  func waiting() async {
    var mayStart = false
    var starts = 0
    let fresh = FreshStart(
      clock: cropt.clock, mayStartAgain: { mayStart }, startAgain: { starts += 1 })
    await cropt.clock.advance(by: 1000)
    #expect(starts == 0, "Nobody used it")

    fresh.wasUsed()
    await cropt.clock.advance(by: 301)
    #expect(starts == 0, "It may not")
    mayStart = true
    await cropt.clock.advance(by: 200)
    fresh.wasUsed()
    await cropt.clock.advance(by: 200)
    #expect(starts == 0, "The user came back")
    await cropt.clock.advance(by: 101)
    #expect(starts == 1)
  }
}
