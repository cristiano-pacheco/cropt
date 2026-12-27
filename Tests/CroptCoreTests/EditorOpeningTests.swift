import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Opening and closing the Editor")
struct EditorOpeningTests {
  private let screen: InMemoryScreen
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let cropt: InMemoryCropt

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(screen: screen, temporaryFiles: disk, saveFolders: folders)
  }

  @Test("Edit opens the Capture and takes its Thumbnail away until the Editor closes")
  func openAndClose() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 10))
    await cropt.capture(CGRect(x: 0, y: 0, width: 20, height: 10))
    await cropt.capture(CGRect(x: 0, y: 0, width: 30, height: 10))
    let second = cropt.quickAccess.thumbnails[1]

    await cropt.controller.perform(.edit, on: second.id)

    let editor = try #require(cropt.editorWindows.open.first)
    #expect(editor.content.crop == CGRect(x: 0, y: 0, width: 20, height: 10))
    #expect(cropt.quickAccess.thumbnails.map(\.preview.width) == [10, 30])

    await cropt.controller.perform(.close, in: editor)

    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.quickAccess.thumbnails.map(\.preview.width) == [10, 20, 30])
    #expect(cropt.user.messages.isEmpty, "Nothing was changed, so there is nothing to confirm")
  }

  @Test("The Thumbnail gives nothing away while its Capture is in the Editor")
  func hiddenThumbnail() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    await cropt.controller.perform(.edit, on: id)

    await cropt.controller.perform(.copy, on: id)
    await cropt.controller.perform(.save, on: id)
    await cropt.controller.perform(.edit, on: id)

    #expect(cropt.clipboard.png == nil)
    #expect(folders.files.isEmpty)
    #expect(cropt.controller.fileForDragging(id) == nil)
    #expect(cropt.editorWindows.open.count == 1)
  }

  @Test("Edit waits for a save of the same Thumbnail")
  func editWhileSaving() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    var editing: Task<Void, Never>?
    folders.whileWriting = {
      editing = Task { await cropt.controller.perform(.edit, on: id) }
      for _ in 0..<10 { await Task.yield() }
      #expect(cropt.editorWindows.open.isEmpty)
    }

    await cropt.controller.perform(.save, on: id)
    await editing?.value

    #expect(cropt.editorWindows.open.count == 1)
    #expect(folders.files.count == 1)
  }

  // MARK: Changes that have not left Cropt

  @Test("Closing with changes that were not exported asks first, and keeps the Editor on request")
  func keepEditing() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    let edited = editor.content

    await cropt.controller.perform(.close, in: editor)

    let message = try #require(cropt.user.messages.first)
    #expect(message.actionTitle == "Discard Changes")
    #expect(message.dismissTitle == "Keep Editing")
    #expect(message.isDestructive)
    #expect(cropt.editorWindows.open.map(\.id) == [editor.id])
    #expect(editor.content == edited)
  }

  @Test("Discarding the changes gives the Thumbnail back as it was")
  func discard() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    cropt.user.acceptsMessages = true

    await cropt.controller.perform(.close, in: editor)

    #expect(cropt.editorWindows.open.isEmpty)
    let image = try await cropt.copyNewestThumbnail()
    #expect(image.width == 40)
    #expect(image.height == 40)
  }

  @Test("Undoing every change leaves nothing to confirm")
  func undone() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    editor.undo()

    await cropt.controller.perform(.close, in: editor)

    #expect(cropt.user.messages.isEmpty)
    #expect(cropt.editorWindows.open.isEmpty)
  }

  @Test("Any way out counts as an Export, and a later change has to be exported again")
  func exportedChanges() async throws {
    for wayOut in ["copy", "save", "drag"] {
      await cropt.capture()
      let editor = try await cropt.editNewestThumbnail()
      editor.chooseCropRatio(.wide)
      #expect(editor.hasUnexportedChanges)

      switch wayOut {
      case "copy": await cropt.controller.perform(.copy, in: editor)
      case "save": await cropt.controller.perform(.save, in: editor)
      default:
        _ = try #require(cropt.controller.fileForDragging(from: editor))
        #expect(editor.hasUnexportedChanges, "The user has not dropped it anywhere yet")
        cropt.controller.fileWasDropped(from: editor)
      }

      #expect(!editor.hasUnexportedChanges, "after \(wayOut)")
      editor.chooseCropRatio(.tall)
      #expect(editor.hasUnexportedChanges, "after \(wayOut)")
      editor.undo()
      await cropt.controller.perform(.close, in: editor)
    }
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("A copy or save that fails is not an Export")
  func failedExport() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    cropt.clipboard.refusesWrites = true
    folders.isFull = true

    await cropt.controller.perform(.copy, in: editor)
    await cropt.controller.perform(.save, in: editor)

    #expect(editor.hasUnexportedChanges)
    #expect(
      cropt.user.messages.map(\.title) == [
        "Cropt could not copy the capture", "Cropt could not save the capture",
      ])
  }

  @Test("Changes made while an earlier version is being saved still have to be exported")
  func editWhileSavingFromTheEditor() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    folders.whileWriting = { editor.chooseCropRatio(.tall) }

    await cropt.controller.perform(.save, in: editor)

    #expect(editor.hasUnexportedChanges)
    #expect(!editor.isSaved)
    editor.undo()
    #expect(!editor.hasUnexportedChanges)
    #expect(editor.isSaved)
  }

  // MARK: The Thumbnail afterwards

  @Test("After an Export, the Thumbnail holds what was exported, not the unedited Capture")
  func thumbnailAfterExport() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await cropt.controller.perform(.save, in: editor)

    await cropt.controller.perform(.close, in: editor)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.sizeOnScreen == editor.content.crop.size)
    #expect(thumbnail.preview.width == Int(editor.content.crop.width))
    #expect(thumbnail.preview.height == Int(editor.content.crop.height))
    #expect(thumbnail.buttons.map(\.title).contains("Saved"))
    let image = try await cropt.copyNewestThumbnail()
    #expect(image.height == Int(editor.content.crop.height))
    #expect(image.height < 40)
  }

  @Test("A drag prepared before the last change still gives what the Editor shows")
  func staleDrag() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    await cropt.controller.prepareForDragging(from: editor)
    editor.chooseCropRatio(.wide)

    let file = try #require(cropt.controller.fileForDragging(from: editor))

    let image = try KnownImage.decode(try #require(disk.files[file]))
    #expect(image.height == Int(editor.content.crop.height))
    #expect(image.height < 40)
  }

  @Test("Closing the Editor deletes the file dragged out of it")
  func deletesDraggedFile() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    _ = try #require(cropt.controller.fileForDragging(from: editor))
    #expect(disk.files.count == 1)

    await cropt.controller.perform(.close, in: editor)

    #expect(disk.files.isEmpty)
  }

  // MARK: Saves and quitting

  @Test("Closing during a save waits for it, and keeps the Editor when it fails")
  func closeWhileSaving() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    folders.isFull = true
    var closing: Task<Void, Never>?
    folders.whileWriting = {
      closing = Task { await cropt.controller.perform(.close, in: editor) }
      for _ in 0..<10 { await Task.yield() }
      #expect(cropt.editorWindows.open.count == 1)
    }

    await cropt.controller.perform(.save, in: editor)
    await closing?.value

    #expect(cropt.editorWindows.open.count == 1)
    #expect(cropt.user.messages.last?.actionTitle == "Discard Changes")
  }

  @Test("Quitting with changes that were not exported asks first", arguments: [true, false])
  func quit(discards: Bool) async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    cropt.user.acceptsMessages = discards

    await cropt.controller.perform(.quit)

    #expect(cropt.user.messages.map(\.actionTitle) == ["Discard Changes"])
    #expect(cropt.application.isRunning == !discards)
    #expect(cropt.editorWindows.open.map(\.id) == [editor.id])
  }
}
