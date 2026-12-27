import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Quitting with Captures that are nowhere else")
struct QuittingTests {
  private let folders = InMemorySaveFolders()
  private let cropt: InMemoryCropt
  private var controller: AppController { cropt.controller }

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)]),
      saveFolders: folders)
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
    case copy, save, drop, pin, editor
  }

  @Test(
    "A Capture that left Cropt or is pinned does not hold up quitting", arguments: Export.allCases)
  private func exported(_ export: Export) async throws {
    await cropt.capture()
    let id = try newest
    switch export {
    case .copy: await controller.perform(.copy, on: id)
    case .save: await controller.perform(.save, on: id)
    case .drop:
      _ = try #require(controller.fileForDragging(id))
      #expect(controller.needsTimeToQuit, "The user has not dropped it anywhere yet")
      controller.fileWasDropped(id)
    case .pin: await controller.perform(.pin, on: id)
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
    "What an After-Capture Action copied, saved or pinned is safe",
    arguments: [
      AfterCaptureAction.copy, .save, .pin,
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
}
