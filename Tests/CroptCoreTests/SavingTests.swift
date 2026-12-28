import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Saving a Thumbnail")
struct SavingTests {
  private let screen: InMemoryScreen
  private let folders = InMemorySaveFolders()
  private let settings = InMemorySettings()
  private let cropt: InMemoryCropt

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(screen: screen, saveFolders: folders, settings: settings)
  }

  @Test("Saving writes the whole image as a PNG named after the date and time of the capture")
  func save() async throws {
    await cropt.capture(CGRect(x: 30, y: 20, width: 40, height: 10))
    cropt.clock.now += 3600

    try await cropt.saveNewestThumbnail()

    #expect(Array(folders.files.keys) == ["/Users/me/Desktop/Cropt 2026-12-27 at 14.05.09.png"])
    let rows = try KnownImage.rows(
      of: KnownImage.decode(try #require(folders.files.values.first)))
    #expect(rows.count == 10)
    #expect(rows.first?.first == KnownImage.Pixel(red: 30, green: 20, blue: 0))
    #expect(rows.last?.last == KnownImage.Pixel(red: 69, green: 29, blue: 0))
    #expect(cropt.quickAccess.thumbnails.count == 1, "Saving keeps the Thumbnail")
  }

  // MARK: The folder

  @Test("The user confirms the folder once, and not again after Cropt restarts")
  func remembersTheFolder() async throws {
    await cropt.capture()
    try await cropt.saveNewestThumbnail()
    await cropt.capture()
    try await cropt.saveNewestThumbnail()
    #expect(folders.timesAskedToChoose == 1)

    let reopened = InMemoryCropt(screen: screen, saveFolders: folders, settings: settings)
    await reopened.capture()
    try await reopened.saveNewestThumbnail()

    #expect(folders.timesAskedToChoose == 1)
    #expect(folders.files.count == 3)
    #expect(cropt.user.messages.isEmpty)
    #expect(reopened.user.messages.isEmpty)
  }

  @Test("Cancelling the folder question saves nothing, and the next save asks again")
  func cancelTheFolder() async throws {
    folders.choice = nil
    await cropt.capture()

    try await cropt.saveNewestThumbnail()
    #expect(folders.files.isEmpty)
    #expect(cropt.user.messages.isEmpty)
    #expect(cropt.quickAccess.thumbnails.count == 1)

    folders.choice = "/Users/me/Pictures"
    try await cropt.saveNewestThumbnail()
    #expect(folders.files.keys.first?.hasPrefix("/Users/me/Pictures/") == true)
  }

  @Test("When the folder is gone, the user is told and saves in another one")
  func folderIsGone() async throws {
    await cropt.capture()
    try await cropt.saveNewestThumbnail()
    folders.unavailable = ["/Users/me/Desktop"]
    folders.choice = "/Users/me/Pictures"
    cropt.user.acceptsMessages = true
    folders.files = [:]

    try await cropt.saveNewestThumbnail()

    #expect(cropt.user.messages.map(\.title) == ["Cropt can no longer save in “Desktop”"])
    #expect(cropt.user.messages.first?.actionTitle == "Choose Folder")
    #expect(folders.files.keys.first?.hasPrefix("/Users/me/Pictures/") == true)
    #expect(cropt.controller.settings[.saveFolder]?.path == "/Users/me/Pictures")
  }

  @Test("The user can close the message about a missing folder and keeps the Thumbnail")
  func folderIsGoneAndDeclined() async throws {
    await cropt.capture()
    try await cropt.saveNewestThumbnail()
    folders.unavailable = ["/Users/me/Desktop"]
    folders.files = [:]

    try await cropt.saveNewestThumbnail()

    #expect(cropt.user.messages.count == 1)
    #expect(folders.timesAskedToChoose == 1)
    #expect(folders.files.isEmpty)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("Cropt follows a folder the user moved")
  func folderMoved() async throws {
    await cropt.capture()
    try await cropt.saveNewestThumbnail()
    folders.moved = ["/Users/me/Desktop": "/Users/me/Work"]
    folders.files = [:]

    try await cropt.saveNewestThumbnail()

    #expect(folders.files.keys.first?.hasPrefix("/Users/me/Work/") == true)
    #expect(cropt.controller.settings[.saveFolder]?.path == "/Users/me/Work")
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("The user is told when the disk refuses the file")
  func failedSave() async throws {
    folders.isFull = true
    await cropt.capture()

    try await cropt.saveNewestThumbnail()

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not save the capture"])
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("Saving never replaces a file: the next ones get a number")
  func neverOverwrites() async throws {
    let name = "/Users/me/Desktop/Cropt 2026-12-27 at 14.05.09"
    let old = Data("the user's own file".utf8)
    folders.files = ["\(name).png": old]
    await cropt.capture()

    try await cropt.saveNewestThumbnail()
    try await cropt.saveNewestThumbnail()

    #expect(Set(folders.files.keys) == ["\(name).png", "\(name) 2.png", "\(name) 3.png"])
    #expect(folders.files["\(name).png"] == old)
  }

  // MARK: While a slow save runs

  @Test(
    "Closing during a save closes the Thumbnail only when the file is safe",
    arguments: [
      true, false,
    ])
  func closeWhileSaving(fails: Bool) async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    folders.isFull = fails
    folders.whileWriting = {
      await cropt.controller.perform(.close, on: id)
      #expect(cropt.quickAccess.thumbnails.count == 1)
    }

    await cropt.controller.perform(.save, on: id)

    #expect(cropt.quickAccess.thumbnails.count == (fails ? 1 : 0))
    #expect(folders.files.count == (fails ? 0 : 1))
  }

  @Test("Asking twice during one save writes one file")
  func saveTwiceAtOnce() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    var second: Task<Void, Never>?
    folders.whileWriting = { [weak folders] in
      folders?.whileWriting = nil
      second = Task { await cropt.controller.perform(.save, on: id) }
      for _ in 0..<10 { await Task.yield() }
    }

    await cropt.controller.perform(.save, on: id)
    await second?.value

    #expect(folders.files.count == 1)
  }

  @Test("Quitting waits for a save, and does not happen when it fails", arguments: [true, false])
  func quitWhileSaving(fails: Bool) async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    folders.isFull = fails
    var quitting: Task<Void, Never>?
    folders.whileWriting = {
      quitting = Task { await cropt.controller.perform(.quit) }
      for _ in 0..<10 { await Task.yield() }
      #expect(cropt.application.isRunning)
    }

    await cropt.controller.perform(.save, on: id)
    await quitting?.value

    #expect(cropt.application.isRunning == fails)
  }
}
