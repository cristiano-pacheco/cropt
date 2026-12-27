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

  @Test("The Editor opens on the display where the user clicked, also when Quick Access moves away")
  func openingDisplay() async throws {
    let other = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 1)
    screen.images[2] = screen.images[1]
    await cropt.capture(on: other)
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    var editing: Task<Void, Never>?
    folders.whileWriting = { [cropt] in
      // Edit waits for this save. A new Capture then takes Quick Access to display 1.
      editing = Task { await cropt.controller.perform(.edit, on: id) }
      while !cropt.quickAccess.thumbnails.isEmpty { await Task.yield() }
      await cropt.capture()
    }

    await cropt.controller.perform(.save, on: id)
    await editing?.value

    let editor = try #require(cropt.editorWindows.open.first)
    #expect(cropt.editorWindows.displays[editor.id] == 2)
  }

  @Test(
    "The Editor that opens after a Capture is on the display of the Capture",
    arguments: [[.openEditor], [.showThumbnail, .openEditor]] as [Set<AfterCaptureAction>])
  func openingDisplayAfterCapture(_ actions: Set<AfterCaptureAction>) async throws {
    cropt.controller.settings[.afterCaptureActions] = actions
    screen.images[2] = screen.images[1]

    await cropt.capture(on: Display(id: 2, size: CGSize(width: 100, height: 50), scale: 1))

    let editor = try #require(cropt.editorWindows.open.first)
    #expect(cropt.editorWindows.displays[editor.id] == 2)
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

  @Test("Edit cancels a Close that still waits for a copy, and the Thumbnail returns")
  func editAfterClose() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    cropt.controller.settings[.copyMode] = .file
    disk.whileWriting = {
      await cropt.controller.perform(.close, on: id)
      #expect(cropt.quickAccess.thumbnails.count == 1, "It waits for the copy")
      await cropt.controller.perform(.edit, on: id)
    }

    await cropt.controller.perform(.copy, on: id)

    let editor = try #require(cropt.editorWindows.open.first)
    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.quickAccess.thumbnails.map(\.id) == [id])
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

  @Test("Undoing back to the original after an Export gives the original back to the Thumbnail")
  func undoneAfterExport() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await cropt.controller.perform(.save, in: editor)
    editor.undo()

    await cropt.controller.perform(.close, in: editor)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.sizeOnScreen == CGSize(width: 40, height: 40))
    #expect(!thumbnail.buttons.map(\.title).contains("Saved"), "Only the edited one was saved")
    #expect(try await cropt.copyNewestThumbnail().height == 40)
  }

  @Test("Saving the unedited image in the Editor marks its Thumbnail as saved")
  func savedUnedited() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    await cropt.controller.perform(.save, in: editor)

    await cropt.controller.perform(.close, in: editor)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.buttons.map(\.title).contains("Saved"))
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

  @Test("Closing the Editor deletes a file that no other app took")
  func deletesDraggedFile() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    _ = try #require(cropt.controller.fileForDragging(from: editor))
    #expect(disk.files.count == 1)

    await cropt.controller.perform(.close, in: editor)

    #expect(disk.files.isEmpty)
  }

  // MARK: An Editor without a Thumbnail

  /// Captures with only the Editor on, so its window has the only copy.
  private func captureIntoEditor() async throws -> Editor {
    cropt.controller.settings[.afterCaptureActions] = [.openEditor]
    await cropt.capture()
    return try #require(cropt.editorWindows.open.first)
  }

  @Test("Closing during a save that fails keeps the only copy of an unedited Capture")
  func closeWhileTheOnlyCopyIsSaved() async throws {
    let editor = try await captureIntoEditor()
    folders.isFull = true
    var closing: Task<Void, Never>?
    folders.whileWriting = {
      closing = Task { await cropt.controller.perform(.close, in: editor) }
      for _ in 0..<10 { await Task.yield() }
    }

    await cropt.controller.perform(.save, in: editor)
    await closing?.value

    #expect(cropt.editorWindows.open.map(\.id) == [editor.id])
    let question = try #require(cropt.user.messages.last)
    #expect(question.actionTitle == "Discard Capture")
    #expect(question.isDestructive)
  }

  @Test("Closing after a copy that failed asks, until an Export works or the user discards it")
  func closeAfterAFailure() async throws {
    let editor = try await captureIntoEditor()
    cropt.clipboard.refusesWrites = true
    await cropt.controller.perform(.copy, in: editor)

    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.editorWindows.open.count == 1)

    let questions = cropt.user.messages.count
    await cropt.controller.perform(.save, in: editor)
    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.user.messages.count == questions, "The file has it now")

    await cropt.capture()
    let other = try #require(cropt.editorWindows.open.first)
    await cropt.controller.perform(.copy, in: other)
    cropt.user.acceptsMessages = true
    await cropt.controller.perform(.close, in: other)
    #expect(cropt.editorWindows.open.isEmpty)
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

  @Test("Closing right after a copy waits for it, and does not ask about what it copied")
  func closeWhileCopying() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)

    let copying = Task { await cropt.controller.perform(.copy, in: editor) }
    await Task.yield()
    await cropt.controller.perform(.close, in: editor)
    await copying.value

    #expect(cropt.user.messages.isEmpty)
    #expect(cropt.editorWindows.open.isEmpty)
    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.preview.height < 40, "It holds what was copied")
  }

  @Test("After two quick copies, the clipboard has the second one")
  func copiesInOrder() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    let editor = try await cropt.editNewestThumbnail()
    for _ in 0..<20 {
      let first = Task { await cropt.controller.perform(.copy, in: editor) }
      await Task.yield()
      editor.choose(.crop)
      #expect(editor.press(at: CGPoint(x: 10, y: 10), tolerance: 1))
      editor.drag(to: CGPoint(x: 13, y: 13))
      editor.release()
      let second = Task { await cropt.controller.perform(.copy, in: editor) }
      await first.value
      await second.value

      #expect(try KnownImage.decode(try #require(cropt.clipboard.png)).width == 3)
      editor.undo()
    }
  }

  @Test("The Thumbnail gets the version exported last, even when an earlier save ends later")
  func slowSave() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    folders.whileWriting = {
      editor.chooseCropRatio(.wide)
      await cropt.controller.perform(.copy, in: editor)
    }

    await cropt.controller.perform(.save, in: editor)
    await cropt.controller.perform(.close, in: editor)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.preview.height < 40)
    #expect(!thumbnail.buttons.map(\.title).contains("Saved"))
  }

  @Test("An image dragged out again is the newest Export, also when it was prepared long before")
  func dragAgain() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 20))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.square)
    await cropt.controller.prepareForDragging(from: editor)
    _ = try #require(cropt.controller.fileForDragging(from: editor))
    cropt.controller.fileWasDropped(from: editor)
    editor.undo()
    editor.chooseCropRatio(.wide)
    await cropt.controller.perform(.copy, in: editor)
    editor.undo()
    editor.chooseCropRatio(.square)

    _ = try #require(cropt.controller.fileForDragging(from: editor))
    cropt.controller.fileWasDropped(from: editor)
    await cropt.controller.perform(.close, in: editor)

    let preview = try #require(cropt.quickAccess.thumbnails.first?.preview)
    #expect(preview.width == preview.height)
  }

  @Test("A failed copy does not hold up closing when the Capture was saved before")
  func failedCopyOfASavedCapture() async throws {
    cropt.controller.settings[.afterCaptureActions] = [.save, .openEditor]
    await cropt.capture()
    let editor = try #require(cropt.editorWindows.open.first)
    cropt.clipboard.refusesWrites = true
    await cropt.controller.perform(.copy, in: editor)

    await cropt.controller.perform(.close, in: editor)

    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.user.messages.count == 1, "Only about the copy")
  }

  @Test("A save of the unedited Capture does not mark the edited one as saved")
  func lateSave() async throws {
    cropt.controller.settings[.afterCaptureActions] = [.showThumbnail, .copy, .save]
    let controller = cropt.controller
    cropt.clipboard.whileWriting = { [cropt] in
      cropt.clipboard.whileWriting = nil
      guard let id = cropt.quickAccess.thumbnails.first?.id else { return }
      Task { await controller.perform(.edit, on: id) }
    }
    folders.whileWriting = { [cropt] in
      while cropt.editorWindows.open.isEmpty { await Task.yield() }
      let editor = cropt.editorWindows.open[0]
      editor.chooseCropRatio(.square)
      await controller.perform(.copy, in: editor)
      await controller.perform(.close, in: editor)
    }

    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 20))

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.preview.width == thumbnail.preview.height)
    #expect(!thumbnail.buttons.contains { $0.title == "Saved" })
  }

  @Test("During a save, saving the same image again does nothing, and a changed one is saved too")
  func saveAgain() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    var second: Task<Void, Never>?
    folders.whileWriting = { [weak folders] in
      folders?.whileWriting = nil
      await cropt.controller.perform(.save, in: editor)
      editor.chooseCropRatio(.wide)
      second = Task { await cropt.controller.perform(.save, in: editor) }
    }

    await cropt.controller.perform(.save, in: editor)
    await second?.value

    let heights = try folders.files.values.map { try KnownImage.decode($0).height }.sorted()
    #expect(heights == [Int(editor.content.crop.height), 40])
    #expect(editor.isSaved)
  }

  @Test("macOS can also end Cropt, and is told to wait only when something could be lost")
  func quitFromOutside() async throws {
    await cropt.capture()
    _ = try await cropt.copyNewestThumbnail()
    #expect(!cropt.controller.needsTimeToQuit)
    let editor = try await cropt.editNewestThumbnail()
    #expect(!cropt.controller.needsTimeToQuit)
    editor.chooseCropRatio(.wide)
    #expect(cropt.controller.needsTimeToQuit)

    #expect(await cropt.controller.mayQuit() == false)
    cropt.user.acceptsMessages = true
    #expect(await cropt.controller.mayQuit())

    #expect(!cropt.controller.needsTimeToQuit, "The user has already answered")
    #expect(cropt.user.messages.count == 2)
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
