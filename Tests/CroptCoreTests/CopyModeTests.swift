import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Copying as an image, a file or both")
struct CopyModeTests {
  private let disk = InMemoryTemporaryFiles()
  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt
  private var settings: AppSettings { cropt.controller.settings }

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(screen: screen, temporaryFiles: disk)
  }

  private func copyNewest() async throws {
    let id = try #require(cropt.quickAccess.thumbnails.last?.id)
    await cropt.controller.perform(.copy, on: id)
  }

  private func closeNewest() async throws {
    let id = try #require(cropt.quickAccess.thumbnails.last?.id)
    await cropt.controller.perform(.close, on: id)
  }

  // MARK: What is on the clipboard

  @Test("An image is copied until the user chooses otherwise, and no file is written")
  func image() async throws {
    await cropt.capture()
    try await copyNewest()

    #expect(cropt.clipboard.png != nil)
    #expect(cropt.clipboard.file == nil)
    #expect(disk.files.isEmpty)
    #expect(CopyMode.allCases.map(\.title) == ["Image", "File", "Image and file"])
  }

  @Test("A file is the one that saving would give")
  func file() async throws {
    settings[.copyMode] = .file
    settings[.imageFormat] = .jpg
    settings[.addsBorder] = true
    await cropt.capture()

    try await copyNewest()

    #expect(cropt.clipboard.png == nil)
    let file = try #require(cropt.clipboard.file)
    #expect(file.lastPathComponent == "Cropt 2026-12-27 at 14.05.09.jpg")
    #expect(try KnownImage.decode(try #require(disk.files[file])).width == 12)
  }

  @Test("Both are the same image, and the image part is always a PNG")
  func both() async throws {
    settings[.copyMode] = .imageAndFile
    settings[.imageFormat] = .jpg
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()

    await cropt.controller.perform(.copy, in: editor)

    let png = try #require(cropt.clipboard.png)
    #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    let file = try #require(cropt.clipboard.file)
    #expect(try KnownImage.decode(try #require(disk.files[file])).width == 10)
  }

  @Test("The user is told when the file cannot be written, and the clipboard stays as it was")
  func fullDisk() async throws {
    settings[.copyMode] = .imageAndFile
    await cropt.capture()
    disk.refusesWrites = true

    try await copyNewest()

    #expect(cropt.clipboard.png == nil)
    #expect(cropt.user.messages.map(\.title) == ["Cropt could not copy the capture"])
  }

  @Test("Copies stay on this Mac until the user chooses otherwise", arguments: CopyMode.allCases)
  func otherDevices(mode: CopyMode) async throws {
    settings[.copyMode] = mode
    await cropt.capture()

    try await copyNewest()
    #expect(!cropt.clipboard.isOfferedToOtherDevices)

    settings[.offersCopiesToOtherDevices] = true
    try await copyNewest()
    #expect(cropt.clipboard.isOfferedToOtherDevices)

    settings[.offersCopiesToOtherDevices] = false
    let editor = try await cropt.editNewestThumbnail()
    await cropt.controller.perform(.copy, in: editor)
    #expect(!cropt.clipboard.isOfferedToOtherDevices)
  }

  // MARK: How long the file exists

  @Test("The file can be pasted after its Thumbnail closed, until something else is copied")
  func pasteAfterClosing() async throws {
    settings[.copyMode] = .file
    await cropt.capture()
    try await copyNewest()
    let file = try #require(cropt.clipboard.file)

    try await closeNewest()
    #expect(disk.files[file] != nil)

    cropt.clipboard.replaceFromAnotherApp()
    await cropt.capture()
    #expect(disk.files.isEmpty, "The next Capture notices that nobody can paste it any more")
  }

  @Test("The file stays as long as its Thumbnail, for an app that still reads it after a paste")
  func readAfterThePaste() async throws {
    settings[.copyMode] = .file
    await cropt.capture()
    try await copyNewest()
    let file = try #require(cropt.clipboard.file)

    cropt.clipboard.replaceFromAnotherApp()
    await cropt.capture()
    #expect(disk.files[file] != nil)

    await cropt.controller.perform(
      .close, on: try #require(cropt.quickAccess.thumbnails.first?.id))
    #expect(disk.files.isEmpty)
  }

  @Test("Copying another Capture deletes the file of a closed Thumbnail, and names never clash")
  func copyAnother() async throws {
    settings[.copyMode] = .file
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 10))
    try await copyNewest()
    let first = try #require(cropt.clipboard.file)
    try await closeNewest()
    await cropt.capture(CGRect(x: 0, y: 0, width: 20, height: 10))

    try await copyNewest()

    let second = try #require(cropt.clipboard.file)
    #expect(second != first)
    #expect(Array(disk.files.keys) == [second])
  }

  @Test("A file copied in the Editor can be pasted after the Editor closed")
  func copyFromTheEditor() async throws {
    settings[.copyMode] = .file
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    await cropt.controller.perform(.copy, in: editor)
    let file = try #require(cropt.clipboard.file)

    await cropt.controller.perform(.close, in: editor)
    try await closeNewest()

    #expect(disk.files[file] != nil)
  }

  @Test("Quitting deletes the copied file, and so does the next start after a forced quit")
  func quit() async throws {
    settings[.copyMode] = .file
    await cropt.capture()
    try await copyNewest()
    let reopened = InMemoryCropt(screen: screen, temporaryFiles: disk)
    await reopened.controller.start()
    #expect(disk.files.isEmpty)

    try await copyNewest()
    #expect(disk.files.count == 1)
    cropt.controller.stop()
    #expect(disk.files.isEmpty)
  }

  @Test("After two quick copies from Thumbnails, the clipboard has the second one")
  func inOrder() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    await cropt.capture(CGRect(x: 0, y: 0, width: 3, height: 3))
    settings[.addsBorder] = true
    let ids = cropt.quickAccess.thumbnails.map(\.id)
    for _ in 0..<20 {
      let first = Task { await cropt.controller.perform(.copy, on: ids[0]) }
      await Task.yield()
      await cropt.controller.perform(.copy, on: ids[1])
      await first.value

      #expect(try KnownImage.decode(try #require(cropt.clipboard.png)).width == 5)
    }
  }

  @Test("Dragging another version out does not change the file already copied")
  func dragAfterCopy() async throws {
    settings[.copyMode] = .file
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await cropt.controller.perform(.copy, in: editor)
    let copied = try #require(cropt.clipboard.file)
    let content = try #require(disk.files[copied])
    #expect(cropt.controller.fileForDragging(from: editor) == copied, "The same image, one file")

    // The user takes back what hid something, and drags that version.
    editor.undo()
    let dragged = try #require(cropt.controller.fileForDragging(from: editor))

    #expect(dragged != copied)
    #expect(disk.files[copied] == content)
    #expect(try KnownImage.decode(try #require(disk.files[dragged])).height == 40)
  }
}
