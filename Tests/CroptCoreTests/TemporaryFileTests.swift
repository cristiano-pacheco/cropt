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
    let rows = try KnownImage.rows(of: KnownImage.decode(try #require(disk.files[file])))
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

  // MARK: Files another app already has

  /// Drags the newest Capture into another app, from its Thumbnail or from the Editor, and closes
  /// where it came from.
  private func dropAndClose(fromEditor: Bool) async throws -> URL {
    let id = try #require(cropt.quickAccess.thumbnails.last?.id)
    if fromEditor {
      let editor = try await cropt.editNewestThumbnail()
      let file = try #require(cropt.controller.fileForDragging(from: editor))
      await cropt.controller.fileWasDropped(from: editor)
      await cropt.controller.perform(.close, in: editor)
      return file
    }
    let file = try #require(cropt.controller.fileForDragging(id))
    await cropt.controller.fileWasDropped(id)
    await cropt.controller.perform(.close, on: id)
    return file
  }

  @Test(
    "A dropped file stays for 10 minutes, also after the Thumbnail or the Editor closed",
    arguments: [false, true])
  func droppedFile(fromEditor: Bool) async throws {
    await cropt.capture()
    let file = try await dropAndClose(fromEditor: fromEditor)

    await cropt.clock.advance(by: 599)
    #expect(disk.files[file] != nil, "The other app may still read it")

    await cropt.clock.advance(by: 1)
    #expect(disk.files.isEmpty)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("A dropped file goes after 10 minutes even while its Thumbnail is open")
  func droppedFromOpenThumbnail() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    _ = try #require(cropt.controller.fileForDragging(id))
    await cropt.controller.fileWasDropped(id)

    await cropt.clock.advance(by: 600)

    #expect(disk.files.isEmpty)
    let again = try #require(cropt.controller.fileForDragging(id))
    #expect(disk.files[again] != nil)
  }

  @Test("Each drop has its own file, so the second app also gets 10 minutes")
  func droppedTwice() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    let first = try #require(cropt.controller.fileForDragging(id))
    await cropt.controller.fileWasDropped(id)
    await cropt.clock.advance(by: 400)

    let second = try #require(cropt.controller.fileForDragging(id))
    await cropt.controller.fileWasDropped(id)
    await cropt.clock.advance(by: 200)

    #expect(second != first)
    #expect(Array(disk.files.keys) == [second])
    await cropt.clock.advance(by: 400)
    #expect(disk.files.isEmpty)
  }

  @Test("A dropped file that is also on the clipboard stays until something else is copied")
  func droppedAndCopied() async throws {
    cropt.controller.settings[.copyMode] = .file
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    await cropt.controller.perform(.copy, on: id)
    let file = try await dropAndClose(fromEditor: false)
    #expect(cropt.clipboard.file == file)

    await cropt.clock.advance(by: 600)
    #expect(disk.files[file] != nil, "The user can still paste it")

    cropt.clipboard.replaceFromAnotherApp()
    await cropt.clock.advance(by: 600)
    #expect(disk.files.isEmpty)
  }

  @Test("A drag cancels a Close that still waits, so the other app finds the file")
  func dragAfterClose() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    var file: URL?
    cropt.saveFolders.whileWriting = {
      await cropt.controller.perform(.close, on: id)
      file = cropt.controller.fileForDragging(id)
    }

    await cropt.controller.perform(.save, on: id)

    #expect(disk.files[try #require(file)] != nil)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("Quitting leaves only what was just dropped, and the next start deletes it")
  func quitAfterDrop() async throws {
    await cropt.capture()
    _ = try await dropAndClose(fromEditor: false)
    // The Mac slept, so the wait has not ended yet, but the time is over.
    cropt.clock.now += 600
    await cropt.capture()
    let recent = try await dropAndClose(fromEditor: true)
    let open = try #require(cropt.quickAccess.thumbnails.first)
    _ = try #require(cropt.controller.fileForDragging(open.id))

    cropt.controller.stop()

    #expect(Array(disk.files.keys) == [recent])
    let reopened = InMemoryCropt(screen: screen, temporaryFiles: disk)
    await reopened.controller.start()
    #expect(disk.files.isEmpty)
  }

  @Test("A file dragged out never changes, even when the user takes back what hid something")
  func handedOverFile() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    let first = try #require(cropt.controller.fileForDragging(from: editor))
    let content = try #require(disk.files[first])
    editor.undo()

    let second = try #require(cropt.controller.fileForDragging(from: editor))

    #expect(second != first)
    #expect(second.lastPathComponent == first.lastPathComponent)
    #expect(disk.files[first] == content)
    #expect(try KnownImage.decode(try #require(disk.files[second])).height == 40)
  }

  @Test("Another Capture with the same name never takes the place of a file already dragged out")
  func sameName() async throws {
    cropt.controller.settings[.fileNamePattern] = "shot"
    await cropt.capture()
    let first = try #require(cropt.quickAccess.thumbnails.first)
    let old = try #require(cropt.controller.fileForDragging(first.id))
    await cropt.controller.perform(.close, on: first.id)
    await cropt.capture()

    let second = try #require(cropt.quickAccess.thumbnails.first)
    let new = try #require(cropt.controller.fileForDragging(second.id))

    #expect(new != old)
    #expect([old, new].map(\.lastPathComponent) == ["shot.png", "shot.png"])
  }

  @Test("Dragging the same image again gives the same file, unless macOS cleared it")
  func dragTwice() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    let first = try #require(cropt.controller.fileForDragging(id))
    #expect(cropt.controller.fileForDragging(id) == first)

    try disk.removeAll()

    let second = try #require(cropt.controller.fileForDragging(id))
    #expect(disk.files[second] != nil)
  }

  @Test("When another app changed the file, the next drag gives the original image")
  func changedByAnotherApp() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 10))
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    let first = try #require(cropt.controller.fileForDragging(id))
    let original = disk.files[first]
    disk.changeInAnotherApp(first)

    let second = try #require(cropt.controller.fileForDragging(id))

    #expect(second != first)
    #expect(disk.files[second] == original)
    await cropt.controller.perform(.close, on: id)
    #expect(disk.files.isEmpty)
  }

  @Test("A drag prepared in advance follows the settings that change before it starts")
  func preparedDrag() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    cropt.controller.settings[.addsBorder] = true
    await cropt.controller.prepareForDragging(id)
    #expect(disk.files.isEmpty, "Only a drag writes a file")
    let bordered = try #require(cropt.controller.fileForDragging(id))
    cropt.controller.settings[.addsBorder] = false

    let plain = try #require(cropt.controller.fileForDragging(id))

    #expect(try KnownImage.decode(try #require(disk.files[bordered])).width == 12)
    #expect(try KnownImage.decode(try #require(disk.files[plain])).width == 10)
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
