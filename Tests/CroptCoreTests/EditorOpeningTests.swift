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
    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [10, 30])

    await cropt.controller.perform(.close, in: editor)

    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [10, 20, 30])
    #expect(cropt.user.messages.isEmpty, "Nothing was changed, so there is nothing to confirm")
  }

  @Test("The Editor opens on the display where the user clicked, also when Quick Access moves away")
  func openingDisplay() async throws {
    let other = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 1)
    screen.images[2] = screen.images[1]
    await cropt.capture(on: other)
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    let editing = Task { await cropt.controller.perform(.edit, on: id) }
    while !cropt.quickAccess.thumbnails.isEmpty { await Task.yield() }
    // Before the Editor is open, a new Capture takes Quick Access to display 1.
    await cropt.capture()
    await editing.value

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

  @Test("Edit does not wait for a save of the same Thumbnail")
  func editWhileSaving() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    folders.whileWriting = {
      await cropt.controller.perform(.edit, on: id)
      #expect(cropt.editorWindows.open.count == 1)
    }

    await cropt.controller.perform(.save, on: id)

    #expect(folders.files.count == 1)
    #expect(cropt.editorWindows.open.first?.isSaved == true)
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

  // MARK: Leaving the Editor without closing it

  @Test("The Thumbnail comes back with the edited image when the user goes elsewhere")
  func setAside() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)

    await cropt.controller.editor(editor, hasFocus: false)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.preview?.height == Int(editor.content.crop.height))
    #expect(thumbnail.sizeOnScreen == editor.content.crop.size)
    #expect(cropt.editorWindows.open.map(\.id) == [editor.id], "The window stays where it is")

    await cropt.controller.editor(editor, hasFocus: true)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  @Test("Edit on that Thumbnail returns to the same Editor, with its undo history and selection")
  func returnToTheEditor() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 25, y: 25))
    let selected = editor.selectedAnnotation?.id
    await cropt.controller.editor(editor, hasFocus: false)

    let same = try await cropt.editNewestThumbnail()

    #expect(same === editor)
    #expect(cropt.editorWindows.open.count == 1)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(editor.selectedAnnotation?.id == selected)
    #expect(editor.canUndo)
  }

  @Test("Each of several Editors brings back its own Thumbnail")
  func severalEditors() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 10))
    await cropt.capture(CGRect(x: 0, y: 0, width: 20, height: 10))
    let second = try await cropt.editNewestThumbnail()
    let first = try await cropt.editNewestThumbnail()
    #expect(cropt.quickAccess.thumbnails.isEmpty)

    await cropt.controller.editor(second, hasFocus: false)
    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [20])

    await cropt.controller.editor(first, hasFocus: false)
    await cropt.controller.perform(.showEditor(second.id))
    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [10])
  }

  @Test("A drag that ends after the keyboard went elsewhere still reaches the Thumbnail")
  func dragWhileLeaving() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.choose(.crop)
    #expect(editor.press(at: CGPoint(x: 10, y: 10), tolerance: 1))
    editor.drag(to: CGPoint(x: 20, y: 20))
    await cropt.controller.editor(editor, hasFocus: false)
    editor.drag(to: CGPoint(x: 33, y: 30))
    editor.release()

    let width = Int(editor.content.crop.width)
    for _ in 0..<1000 where cropt.quickAccess.thumbnails.first?.preview?.width != width {
      try await Task.sleep(for: .milliseconds(2))
    }

    #expect(cropt.quickAccess.thumbnails.first?.preview?.width == width)
    #expect(editor.canUndo)
  }

  @Test(
    "A slow old picture never replaces a newer one, which hides something",
    .timeLimit(.minutes(1)))
  func slowOldPicture() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "p")
    // Many long strokes take a while to draw.
    for _ in 0..<20 {
      editor.drag(along: (0..<400).map { CGPoint(x: ($0 * 37) % 100, y: ($0 * 61) % 50) })
    }
    var isOldDone = false
    let old = Task {
      await cropt.controller.editor(editor, hasFocus: false)
      isOldDone = true
    }
    for _ in 0..<20 { await Task.yield() }
    await cropt.controller.editor(editor, hasFocus: true)
    editor.change { $0.annotations = [] }
    editor.chooseTool(withKey: "b")
    editor.drag(from: .zero, to: CGPoint(x: 100, y: 50))

    await cropt.controller.editor(editor, hasFocus: false)
    try #require(!isOldDone, "The old picture is not slow enough to test anything")
    let new = try KnownImage.rows(of: #require(cropt.quickAccess.thumbnails.first?.preview))
    await old.value

    let last = try KnownImage.rows(of: #require(cropt.quickAccess.thumbnails.first?.preview))
    let isSame = last == new
    #expect(isSame)
  }

  @Test("Text being written is in the picture and stays open")
  func typeWhileLeaving() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "t")
    editor.drag(from: CGPoint(x: 5, y: 25), to: CGPoint(x: 5, y: 25))
    editor.write("Hello")

    await cropt.controller.editor(editor, hasFocus: false)

    #expect(editor.isTyping)
    let preview = try #require(cropt.quickAccess.thumbnails.first?.preview)
    #expect(
      try KnownImage.rows(of: preview)
        != KnownImage.rows(of: KnownImage.make(width: 100, height: 50)))
  }

  /// Every way out of a Thumbnail, as the pixels another app gets.
  @Test("A Thumbnail never gives out what a Redaction hides", arguments: [true, false])
  func redactedThumbnail(isEditorOpen: Bool) async throws {
    let secret = CGRect(x: 10, y: 10, width: 60, height: 30)
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    let captured = try KnownImage.decode(try #require(await copiedPNG()))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "b")
    editor.drag(from: secret.origin, to: CGPoint(x: secret.maxX, y: secret.maxY))
    if isEditorOpen {
      await cropt.controller.editor(editor, hasFocus: false)
    } else {
      await cropt.controller.perform(.close, in: editor)
    }
    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)

    var images = [try #require(thumbnail.preview)]
    images.append(try KnownImage.decode(try #require(await copiedPNG())))
    await cropt.controller.perform(.save, on: thumbnail.id)
    images.append(try KnownImage.decode(try #require(folders.files.values.first)))
    let file = try #require(cropt.controller.fileForDragging(thumbnail.id))
    images.append(try KnownImage.decode(try #require(disk.files[file])))
    await cropt.controller.perform(.pin, on: thumbnail.id)
    images.append(try #require(cropt.pins.pins.first?.image))

    let original = try KnownImage.rows(of: captured)
    for (index, image) in images.enumerated() {
      let rows = try KnownImage.rows(of: image)
      let same = (10..<40).flatMap { y in (10..<70).map { rows[y][$0] == original[y][$0] } }
      #expect(same.count { $0 } < 40, "image \(index)")
      #expect(rows[45][90] == original[45][90], "image \(index)")
    }
  }

  private func copiedPNG() async -> Data? {
    guard let id = cropt.quickAccess.thumbnails.last?.id else { return nil }
    await cropt.controller.perform(.copy, on: id)
    return cropt.clipboard.png
  }

  // MARK: Closing keeps the edits

  @Test("Closing never asks, and opening again gives the marks as objects")
  func closeAndOpenAgain() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 25, y: 25))
    editor.chooseCropRatio(.wide)

    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.user.messages.isEmpty)
    #expect(cropt.editorWindows.open.isEmpty)
    #expect(try await cropt.copyNewestThumbnail().height == Int(editor.content.crop.height))

    let again = try await cropt.editNewestThumbnail()
    #expect(again !== editor)
    #expect(again.content == editor.content)
    #expect(again.renderer.imageBounds.size == CGSize(width: 40, height: 40))
    again.resetCrop()
    await cropt.controller.perform(.close, in: again)
    #expect(try await cropt.copyNewestThumbnail().height == 40, "Nothing was lost with the crop")
  }

  @Test("A Redaction keeps its colours when the Editor opens again")
  func sameColors() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "b")
    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 70, y: 40))
    await cropt.controller.perform(.close, in: editor)
    let first = try KnownImage.rows(of: try await cropt.copyNewestThumbnail())

    let again = try await cropt.editNewestThumbnail()
    again.deleteSelection()
    again.change { $0.annotations = [] }
    again.chooseTool(withKey: "b")
    again.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 70, y: 40))
    await cropt.controller.perform(.close, in: again)

    #expect(try KnownImage.rows(of: try await cropt.copyNewestThumbnail()) == first)
  }

  @Test("A copy or save that fails changes nothing")
  func failedExport() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    cropt.clipboard.refusesWrites = true
    folders.isFull = true

    await cropt.controller.perform(.copy, in: editor)
    await cropt.controller.perform(.save, in: editor)

    #expect(cropt.controller.needsTimeToQuit)
    #expect(!editor.isSaved)
    #expect(
      cropt.user.messages.map(\.title) == [
        "Cropt could not copy the capture", "Cropt could not save the capture",
      ])
  }

  @Test("Changes made while an earlier version is being saved are not saved")
  func editWhileSavingFromTheEditor() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    folders.whileWriting = { editor.chooseCropRatio(.tall) }

    await cropt.controller.perform(.save, in: editor)

    #expect(!editor.isSaved)
    editor.undo()
    #expect(editor.isSaved)
  }

  @Test("Closing the Thumbnail of an open Editor closes both")
  func closeBoth() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    await cropt.controller.editor(editor, hasFocus: false)

    await cropt.controller.perform(
      .close, on: try #require(cropt.quickAccess.thumbnails.first?.id))

    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  // MARK: The Thumbnail afterwards

  @Test("The Thumbnail of a saved edit says so")
  func thumbnailAfterExport() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await cropt.controller.perform(.save, in: editor)

    await cropt.controller.perform(.close, in: editor)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.sizeOnScreen == editor.content.crop.size)
    #expect(thumbnail.preview?.width == Int(editor.content.crop.width))
    #expect(thumbnail.preview?.height == Int(editor.content.crop.height))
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

  @Test("Closing the Thumbnail deletes a file that no other app took")
  func deletesDraggedFile() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    _ = try #require(cropt.controller.fileForDragging(from: editor))
    #expect(disk.files.count == 1)

    await cropt.controller.perform(.close, in: editor)
    await cropt.controller.perform(
      .close, on: try #require(cropt.quickAccess.thumbnails.first?.id))

    #expect(disk.files.isEmpty)
  }

  @Test("An Editor that opened without a Thumbnail gets one")
  func editorAlone() async throws {
    cropt.controller.settings[.afterCaptureActions] = [.openEditor]
    await cropt.capture()
    let editor = try #require(cropt.editorWindows.open.first)
    #expect(cropt.quickAccess.thumbnails.isEmpty)

    await cropt.controller.perform(.close, in: editor)

    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: Saves and quitting

  @Test("Closing during a save that fails keeps the edits in the Thumbnail")
  func closeWhileSaving() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    folders.isFull = true
    folders.whileWriting = { await cropt.controller.perform(.close, in: editor) }

    await cropt.controller.perform(.save, in: editor)

    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.user.messages.map(\.title) == ["Cropt could not save the capture"])
    #expect(try await cropt.copyNewestThumbnail().height == Int(editor.content.crop.height))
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

  @Test("The Thumbnail gets what the Editor showed last, also when an earlier save ends later")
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
    #expect(try #require(thumbnail.preview).height < 40)
    #expect(!thumbnail.buttons.map(\.title).contains("Saved"))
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
    #expect(thumbnail.preview?.width == thumbnail.preview?.height)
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

    #expect(cropt.user.messages.map(\.actionTitle) == ["Quit and Discard"])
    #expect(cropt.application.isRunning == !discards)
    #expect(cropt.editorWindows.open.map(\.id) == [editor.id])
  }
}
