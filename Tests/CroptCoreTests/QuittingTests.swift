import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Quitting with Captures that are nowhere else")
struct QuittingTests {
  private let folders = InMemorySaveFolders()
  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt
  private var controller: AppController { cropt.controller }

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(screen: screen, saveFolders: folders)
  }

  private var newest: Thumbnail.ID {
    get throws { try #require(cropt.quickAccess.thumbnails.last?.id) }
  }

  @Test("One question covers all of them, and Cropt stays open unless the user agrees")
  func asksOnce() async throws {
    await cropt.capture()
    await cropt.capture()
    await cropt.capture()
    #expect(controller.needsTimeToQuit, "Logging out waits for the answer too")

    await controller.perform(.quit)

    #expect(cropt.application.isRunning)
    #expect(cropt.quickAccess.thumbnails.count == 3)
    let question = try #require(cropt.user.messages.first)
    #expect(question.title == "Quit and lose 3 captures?")
    #expect(question.actionTitle == "Quit and Discard")
    #expect(question.dismissTitle == "Cancel")
    #expect(question.isDestructive)

    cropt.user.acceptsMessages = true
    await controller.perform(.quit)
    #expect(!cropt.application.isRunning)
    #expect(cropt.user.messages.count == 2)
    #expect(!controller.needsTimeToQuit, "The user has already answered")
  }

  @Test("The question counts only what is nowhere else")
  func countsOnlyWhatIsLost() async throws {
    await cropt.capture()
    _ = try await cropt.copyNewestThumbnail()
    await cropt.capture()

    #expect(await !controller.mayQuit())

    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?"])
  }

  private enum Export: CaseIterable {
    case copy, copyBoth, save, drop, editor
  }

  @Test(
    "A Capture that left Cropt does not hold up quitting", arguments: Export.allCases)
  private func exported(_ export: Export) async throws {
    await cropt.capture()
    let id = try newest
    switch export {
    case .copy: await controller.perform(.copy, on: id)
    case .copyBoth:
      // The clipboard keeps the image itself after the file is gone.
      controller.settings[.copyMode] = .imageAndFile
      await controller.perform(.copy, on: id)
    case .save: await controller.perform(.save, on: id)
    case .drop:
      _ = try #require(controller.fileForDragging(id))
      #expect(controller.needsTimeToQuit, "The user has not dropped it anywhere yet")
      controller.fileWasDropped(id)
    case .editor:
      let editor = try await cropt.editNewestThumbnail()
      await controller.perform(.copy, in: editor)
      #expect(!controller.needsTimeToQuit)
      await controller.perform(.close, in: editor)
    }

    #expect(!controller.needsTimeToQuit)
    await controller.perform(.quit)
    #expect(!cropt.application.isRunning)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("A copy or save that fails does not count")
  func failures() async throws {
    await cropt.capture()
    cropt.clipboard.refusesWrites = true
    folders.isFull = true
    await controller.perform(.copy, on: try newest)
    await controller.perform(.save, on: try newest)

    #expect(await !controller.mayQuit())

    #expect(cropt.user.messages.last?.title == "Quit and lose 1 capture?")
  }

  @Test("A Capture that was closed is not asked about")
  func closed() async throws {
    await cropt.capture()
    await controller.perform(.close, on: try newest)

    #expect(!controller.needsTimeToQuit)
  }

  @Test(
    "A Capture in an Editor counts too, with and without a Thumbnail",
    arguments: [[.openEditor], [.showThumbnail, .openEditor]] as [Set<AfterCaptureAction>])
  func inTheEditor(actions: Set<AfterCaptureAction>) async throws {
    controller.settings[.afterCaptureActions] = actions
    await cropt.capture()

    #expect(await !controller.mayQuit())

    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?"])
  }

  @Test("After agreeing to discard changes in an Editor, the user is not asked about it again")
  func changesInTheEditor() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    cropt.user.acceptsMessages = true

    #expect(await controller.mayQuit())

    #expect(cropt.user.messages.map(\.actionTitle) == ["Discard Changes"])
  }

  @Test(
    "What an After-Capture Action copied or saved is safe",
    arguments: [
      AfterCaptureAction.copy, .save,
    ])
  func afterCapture(action: AfterCaptureAction) async throws {
    controller.settings[.afterCaptureActions] = [.showThumbnail, .openEditor, action]
    await cropt.capture()

    #expect(!controller.needsTimeToQuit)
  }

  @Test("A Capture that is not ready yet counts too")
  func stillPreparing() async throws {
    controller.settings[.asksForName] = true
    var maySoonQuit: Bool?
    cropt.namePrompt.whileAsking = {
      #expect(controller.needsTimeToQuit)
      maySoonQuit = await controller.mayQuit()
    }

    await cropt.capture()

    #expect(maySoonQuit == false)
    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?"])
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("A Thumbnail dropped into another app while its Editor opens does not count")
  func droppedDuringEditing() async throws {
    await cropt.capture()
    let id = try newest
    _ = try #require(controller.fileForDragging(id))
    _ = try await cropt.editNewestThumbnail()

    controller.fileWasDropped(id)

    #expect(!controller.needsTimeToQuit)
  }

  @Test("Cropt stays open when a copy fails while it waits for a save that works")
  func failureWhileWaiting() async throws {
    await cropt.capture()
    let id = try newest
    await controller.perform(.copy, on: id)
    cropt.clipboard.refusesWrites = true
    var quitting: Task<Bool, Never>?
    folders.whileWriting = {
      quitting = Task { await controller.mayQuit() }
      await Task.yield()
      await controller.perform(.copy, on: id)
    }

    await controller.perform(.save, on: id)

    #expect(await quitting?.value == false)
  }

  @Test("A save that starts during the question about an Editor is waited for")
  func saveDuringTheQuestion() async throws {
    await cropt.capture()
    let other = try newest
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    cropt.user.acceptsMessages = true
    folders.whileWriting = { for _ in 0..<20 { await Task.yield() } }
    var saving: Task<Void, Never>?
    cropt.user.whileReading = {
      saving = Task { await controller.perform(.save, on: other) }
      for _ in 0..<5 { await Task.yield() }
    }

    #expect(await controller.mayQuit())

    #expect(folders.files.count == 1)
    #expect(cropt.user.messages.map(\.actionTitle) == ["Discard Changes"])
    await saving?.value
  }

  @Test("A copy still running when the user quits is waited for")
  func runningCopy() async throws {
    await cropt.capture()
    let id = try newest
    var quitting: Task<Void, Never>?
    cropt.clipboard.whileWriting = {
      quitting = Task { await controller.perform(.quit) }
    }

    await controller.perform(.copy, on: id)
    await quitting?.value

    #expect(!cropt.application.isRunning)
    #expect(cropt.user.messages.isEmpty)
  }

  // MARK: Copied only as a file

  @Test("A Capture copied only as a file counts, because quitting deletes the file")
  func copiedAsFile() async throws {
    controller.settings[.copyMode] = .file
    await cropt.capture()
    await controller.perform(.copy, on: try newest)
    #expect(controller.needsTimeToQuit)

    await controller.perform(.close, on: try newest)

    #expect(controller.needsTimeToQuit, "Now the file on the clipboard is the only copy")
    #expect(await !controller.mayQuit())
    let question = try #require(cropt.user.messages.first)
    #expect(question.title == "Quit and lose 1 capture?")
    #expect(question.text.contains("deletes copied files"))
    cropt.clipboard.replaceFromAnotherApp()
    #expect(!controller.needsTimeToQuit, "It is already gone")
  }

  @Test("So does one that an After-Capture Action copied as a file, without a Thumbnail")
  func automaticallyCopiedAsFile() async throws {
    controller.settings[.copyMode] = .file
    controller.settings[.afterCaptureActions] = [.copy]
    await cropt.capture()

    #expect(await !controller.mayQuit())

    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?"])
  }

  @Test("An edited image copied only as a file counts once, before and after the Editor closes")
  func editedAndCopiedAsFile() async throws {
    controller.settings[.copyMode] = .file
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await controller.perform(.copy, in: editor)
    #expect(await !controller.mayQuit())

    await controller.perform(.close, in: editor)
    #expect(await !controller.mayQuit())

    #expect(
      cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?", "Quit and lose 1 capture?"])
  }

  @Test("Copying a saved image as a file does not make it less safe")
  func savedThenCopiedAsFile() async throws {
    controller.settings[.copyMode] = .file
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await controller.perform(.save, in: editor)
    await controller.perform(.copy, in: editor)
    #expect(!controller.needsTimeToQuit)

    await controller.perform(.close, in: editor)

    #expect(!controller.needsTimeToQuit)
  }

  // MARK: Pins

  @Test("A pinned Capture counts once, with and without its Thumbnail, until the Pin closes")
  func pinned() async throws {
    await cropt.capture()
    await controller.perform(.pin, on: try newest)
    await controller.perform(.pin, on: try newest)
    #expect(await !controller.mayQuit())

    await controller.perform(.close, on: try newest)
    #expect(await !controller.mayQuit())

    #expect(
      cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?", "Quit and lose 1 capture?"])
    #expect(cropt.user.messages.last?.text.contains("closes pins") == true)
    for pin in cropt.pins.pins { controller.perform(.close, on: pin.id) }
    #expect(!controller.needsTimeToQuit)
  }

  @Test("A Capture that only an After-Capture Action pinned counts")
  func automaticallyPinned() async throws {
    controller.settings[.afterCaptureActions] = [.pin]
    await cropt.capture()

    #expect(controller.needsTimeToQuit)
  }

  @Test("A Pin whose Capture was saved, before or after pinning, does not hold up quitting")
  func pinnedAndSaved() async throws {
    await cropt.capture()
    await controller.perform(.pin, on: try newest)
    await controller.perform(.save, on: try newest)
    await controller.perform(.pin, on: try newest)
    await controller.perform(.close, on: try newest)

    #expect(cropt.pins.pins.count == 2)
    #expect(!controller.needsTimeToQuit)
  }

  @Test("With a Pin left, closing the Editor after a failed copy still asks")
  func pinnedAndInTheEditor() async throws {
    controller.settings[.afterCaptureActions] = [.pin, .openEditor]
    await cropt.capture()
    let editor = try #require(cropt.editorWindows.open.first)
    cropt.clipboard.refusesWrites = true
    await controller.perform(.copy, in: editor)

    await controller.perform(.close, in: editor)

    #expect(cropt.editorWindows.open.count == 1)
    #expect(cropt.user.messages.last?.actionTitle == "Discard Capture")
  }

  @Test("After discarding changes in the Editor, the original in a Pin or a copied file counts")
  func originalOutsideTheEditor() async throws {
    for action in [ThumbnailAction.pin, .copy] {
      let cropt = InMemoryCropt(screen: screen)
      cropt.controller.settings[.copyMode] = .file
      cropt.user.acceptsMessages = true
      await cropt.capture()
      let id = try #require(cropt.quickAccess.thumbnails.first?.id)
      await cropt.controller.perform(action, on: id)
      let editor = try await cropt.editNewestThumbnail()
      editor.chooseCropRatio(.wide)

      #expect(await cropt.controller.mayQuit())

      #expect(
        cropt.user.messages.map(\.actionTitle) == ["Discard Changes", "Quit and Discard"],
        "after \(action)")
    }
  }

  // MARK: Scrolling Captures

  private static let wholeDisplay = AreaSelection(
    display: Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1),
    rect: CGRect(x: 0, y: 0, width: 100, height: 50))

  /// Starts a Scrolling Capture with one image, and runs `body` when it is joined.
  private func scroll(_ body: @escaping () async -> Void) async {
    cropt.user.selection = Self.wholeDisplay
    cropt.scrollingControls.decide = { progress in
      if progress.canChoose { Task { await body() } }
      return nil
    }
    await controller.perform(.captureScrolling)
  }

  @Test("A Scrolling Capture in progress counts, and goes on when the user stays")
  func scrolling() async throws {
    let controls = cropt.scrollingControls
    await scroll {
      #expect(controller.needsTimeToQuit)
      await controller.perform(.quit)
      #expect(controls.openArea != nil)
      controls.userChooses(.finish)
    }

    #expect(cropt.application.isRunning)
    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?"])
    #expect(cropt.user.messages.first?.text.contains("scrolling capture") == true)
    #expect(cropt.quickAccess.thumbnails.count == 1, "Finish still gives the image")
  }

  @Test("A finished Scrolling Capture counts while Cropt prepares it")
  func preparingScrolling() async throws {
    var neededTime: Bool?
    let controls = cropt.scrollingControls
    cropt.user.selection = Self.wholeDisplay
    controls.decide = { progress in
      if !progress.canChoose { neededTime = controller.needsTimeToQuit }
      return .finish
    }

    await controller.perform(.captureScrolling)

    #expect(neededTime == true)
  }

  @Test("A cancelled Scrolling Capture does not count")
  func cancelledScrolling() async throws {
    await scroll { cropt.scrollingControls.userChooses(.cancel) }

    #expect(!controller.needsTimeToQuit)
  }

  // MARK: Crops

  @Test("After only a crop left Cropt, the original counts when it comes back")
  func exportedCrop() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await controller.perform(.copy, in: editor)
    #expect(!controller.needsTimeToQuit, "The Editor shows what was copied")
    editor.undo()
    #expect(controller.needsTimeToQuit)

    await controller.perform(.close, in: editor)

    #expect(await !controller.mayQuit())
    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 1 capture?"])
  }

  @Test("When the original left Cropt from the Editor, a crop made later does not change that")
  func exportedOriginal() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    await controller.perform(.copy, in: editor)
    editor.chooseCropRatio(.wide)
    editor.undo()

    await controller.perform(.close, in: editor)

    #expect(!controller.needsTimeToQuit)
  }
}
