import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("After-Capture Actions")
struct AfterCaptureTests {
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let store = InMemorySettings()
  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt
  private var settings: AppSettings { cropt.controller.settings }

  init() throws {
    screen = InMemoryScreen(images: [
      1: try KnownImage.make(width: 100, height: 50),
      2: try KnownImage.make(width: 200, height: 100),
    ])
    cropt = InMemoryCropt(
      screen: screen, temporaryFiles: disk, saveFolders: folders, settings: store)
  }

  private var newestButtons: [String] {
    cropt.quickAccess.thumbnails.last?.buttons.map(\.title) ?? []
  }

  /// Every way to turn the five actions on and off, except all of them off.
  nonisolated private static let combinations: [Set<AfterCaptureAction>] = (1..<32).map { bits in
    Set(
      AfterCaptureAction.allCases.enumerated().filter { bits & (1 << $0.offset) != 0 }.map(
        \.element))
  }

  // MARK: Combinations

  @Test("Only showing the Thumbnail is on until the user changes it, also after a restart")
  func defaults() async {
    #expect(settings[.afterCaptureActions] == [.showThumbnail])
    #expect(
      AfterCaptureAction.allCases.map(\.title) == [
        "Show the thumbnail", "Copy", "Save", "Open the Editor", "Pin to the screen",
      ])
    settings[.afterCaptureActions] = [.copy, .pin]

    let reopened = InMemoryCropt(settings: store).controller.settings
    #expect(reopened[.afterCaptureActions] == [.copy, .pin])
  }

  @Test("Each combination does exactly what it says", arguments: combinations)
  func combination(actions: Set<AfterCaptureAction>) async throws {
    settings[.afterCaptureActions] = actions

    await cropt.capture(CGRect(x: 0, y: 0, width: 20, height: 10))

    #expect((cropt.clipboard.png != nil) == actions.contains(.copy))
    #expect(folders.files.count == (actions.contains(.save) ? 1 : 0))
    #expect(cropt.pins.pins.count == (actions.contains(.pin) ? 1 : 0))
    #expect(cropt.editorWindows.open.count == (actions.contains(.openEditor) ? 1 : 0))
    let showsThumbnail = actions.contains(.showThumbnail)
    // The Thumbnail waits while its Capture is in the Editor.
    let isThumbnailOnScreen = showsThumbnail && !actions.contains(.openEditor)
    #expect(cropt.quickAccess.thumbnails.count == (isThumbnailOnScreen ? 1 : 0))
    #expect(cropt.user.messages.isEmpty)

    if let editor = cropt.editorWindows.open.first {
      await cropt.controller.perform(.close, in: editor)
      #expect(cropt.quickAccess.thumbnails.count == (showsThumbnail ? 1 : 0))
    }
    if showsThumbnail {
      #expect(newestButtons.contains("Saved") == actions.contains(.save))
    }
  }

  @Test("The actions give the whole image, in its size and on its display")
  func image() async throws {
    let retina = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2)
    settings[.afterCaptureActions] = [.copy, .save, .openEditor, .pin]

    await cropt.capture(CGRect(x: 30, y: 20, width: 40, height: 10), on: retina)

    let first = KnownImage.Pixel(red: 60, green: 40, blue: 0)
    for data in [cropt.clipboard.png, folders.files.values.first] {
      let rows = try KnownImage.rows(of: KnownImage.decode(try #require(data)))
      #expect(rows.count == 20)
      #expect(rows.first?.count == 80)
      #expect(rows.first?.first == first)
    }
    let pin = try #require(cropt.pins.pins.first)
    #expect(pin.sizeOnScreen == CGSize(width: 40, height: 10))
    #expect(pin.display == retina)
    let editor = try #require(cropt.editorWindows.open.first)
    #expect(editor.renderer.imageBounds.size == CGSize(width: 80, height: 20))
  }

  @Test("Every Capture Mode is followed by the actions")
  func otherModes() async throws {
    settings[.afterCaptureActions] = [.pin]
    let display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1)
    cropt.user.selection = AreaSelection(
      display: display, rect: CGRect(x: 0, y: 0, width: 10, height: 10))

    await cropt.controller.perform(.captureAreaWithSelfTimer)

    #expect(cropt.pins.pins.count == 1)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  // MARK: The Editor without a Thumbnail

  @Test("An Editor opened without a Thumbnail exports as usual and leaves nothing behind")
  func editorAlone() async throws {
    settings[.afterCaptureActions] = [.openEditor]
    settings[.copyMode] = .imageAndFile
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try #require(cropt.editorWindows.open.first)
    editor.chooseCropRatio(.wide)

    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.user.messages.map(\.actionTitle) == ["Discard Changes"])
    #expect(cropt.editorWindows.open.count == 1)

    await cropt.controller.perform(.copy, in: editor)
    let copied = try KnownImage.decode(try #require(cropt.clipboard.png))
    #expect(copied.height == Int(editor.content.crop.height))
    await cropt.controller.perform(.close, in: editor)

    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    cropt.clipboard.replaceFromAnotherApp()
    await cropt.capture()
    #expect(disk.files.isEmpty)
  }

  @Test("With the Thumbnail and the Editor on, the Thumbnail returns with the edited image")
  func editorAndThumbnail() async throws {
    settings[.afterCaptureActions] = [.showThumbnail, .openEditor]
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try #require(cropt.editorWindows.open.first)
    editor.chooseCropRatio(.wide)
    await cropt.controller.perform(.copy, in: editor)

    await cropt.controller.perform(.close, in: editor)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(thumbnail.preview.height == Int(editor.content.crop.height))
  }

  // MARK: Nothing chosen

  @Test("With no action on, Cropt warns before capturing, because the Capture would be lost")
  func noActions() async throws {
    settings[.afterCaptureActions] = []

    await cropt.capture()

    #expect(cropt.user.timesAskedToSelect == 0)
    #expect(cropt.user.messages.map(\.title) == ["This capture would be lost"])
    #expect(cropt.user.messages.first?.actionTitle == "Open Settings")
    #expect(!cropt.settingsWindow.isOpen)

    cropt.user.acceptsMessages = true
    await cropt.capture()
    #expect(cropt.settingsWindow.isOpen)
  }

  @Test("Turning the last action off during a selection does not lose that Capture")
  func turnedOffMeanwhile() async throws {
    cropt.user.whileSelecting = { settings[.afterCaptureActions] = [] }

    await cropt.capture()

    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: Failures

  @Test("When actions fail, the others go on, the user is told, and the Thumbnail keeps the image")
  func failures() async throws {
    settings[.afterCaptureActions] = [.copy, .save, .pin]
    cropt.clipboard.refusesWrites = true
    folders.isFull = true

    await cropt.capture()

    #expect(cropt.pins.pins.count == 1)
    #expect(
      cropt.user.messages.map(\.title) == [
        "Cropt could not copy the capture", "Cropt could not save the capture",
      ])
    #expect(newestButtons == ["Copy", "Save", "Edit", "Pin", "Close"])
  }

  @Test("The Thumbnail that appears after a failed copy knows that the save worked")
  func failedCopy() async throws {
    settings[.afterCaptureActions] = [.copy, .save]
    cropt.clipboard.refusesWrites = true

    await cropt.capture()

    #expect(folders.files.count == 1)
    #expect(newestButtons.contains("Saved"))
  }

  @Test("Cancelling the question about the folder keeps the image too")
  func cancelledFolder() async throws {
    settings[.afterCaptureActions] = [.save]
    folders.choice = nil

    await cropt.capture()

    #expect(cropt.user.messages.isEmpty)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("After a failure with the Editor open, the Thumbnail comes when the Editor closes")
  func failureWithEditor() async throws {
    settings[.afterCaptureActions] = [.copy, .openEditor]
    cropt.clipboard.refusesWrites = true

    await cropt.capture()

    let editor = try #require(cropt.editorWindows.open.first)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: While a slow save runs

  @Test("The next Capture does not wait for the save of the one before")
  func captureDuringSave() async throws {
    settings[.afterCaptureActions] = [.showThumbnail, .save]
    folders.whileWriting = { [weak folders] in
      folders?.whileWriting = nil
      #expect(cropt.quickAccess.thumbnails.count == 1, "It is there before the save ends")
      await cropt.capture()
    }

    await cropt.capture()

    #expect(cropt.quickAccess.thumbnails.count == 2)
    #expect(folders.files.count == 2)
  }

  @Test("Quitting waits for the automatic save, and not when it fails", arguments: [true, false])
  func quitDuringSave(fails: Bool) async throws {
    settings[.afterCaptureActions] = [.save]
    folders.isFull = fails
    var quitting: Task<Void, Never>?
    folders.whileWriting = {
      #expect(cropt.controller.needsTimeToQuit)
      quitting = Task { await cropt.controller.perform(.quit) }
      for _ in 0..<10 { await Task.yield() }
      #expect(cropt.application.isRunning)
    }

    await cropt.capture()
    await quitting?.value

    #expect(cropt.application.isRunning == fails)
  }

  @Test("Closing the Thumbnail during the automatic save closes it once the file is safe")
  func closeDuringSave() async throws {
    settings[.afterCaptureActions] = [.showThumbnail, .save]
    folders.whileWriting = {
      guard let id = cropt.quickAccess.thumbnails.first?.id else { return }
      await cropt.controller.perform(.close, on: id)
    }

    await cropt.capture()

    #expect(folders.files.count == 1)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  // MARK: Before the save starts

  @Test("Quitting while the copy runs waits for the copy and for the save after it")
  func quitDuringCopy() async throws {
    settings[.afterCaptureActions] = [.copy, .save]
    var quitting: Task<Void, Never>?
    cropt.clipboard.whileWriting = {
      #expect(cropt.controller.needsTimeToQuit)
      quitting = Task { await cropt.controller.perform(.quit) }
    }

    await cropt.capture()
    await quitting?.value

    #expect(folders.files.count == 1)
    #expect(!cropt.application.isRunning)
    #expect(!cropt.controller.needsTimeToQuit)
  }

  @Test("Quitting also waits for a save that starts while it waits for another")
  func quitDuringTwoSaves() async throws {
    settings[.afterCaptureActions] = [.showThumbnail]
    await cropt.capture()
    await cropt.capture()
    let ids = cropt.quickAccess.thumbnails.map(\.id)
    var others: [Task<Void, Never>] = []
    folders.whileWriting = { [weak folders] in
      folders?.whileWriting = { for _ in 0..<20 { await Task.yield() } }
      others.append(Task { await cropt.controller.perform(.quit) })
      for _ in 0..<10 { await Task.yield() }
      others.append(Task { await cropt.controller.perform(.save, on: ids[1]) })
      for _ in 0..<10 { await Task.yield() }
    }
    var filesAtQuit = 0
    cropt.application.whenQuitting = { filesAtQuit = folders.files.count }

    await cropt.controller.perform(.save, on: ids[0])
    for other in others { await other.value }

    #expect(filesAtQuit == 2)
  }

  @Test("Closing the Thumbnail while the copy runs keeps it when the save then fails")
  func closeDuringCopy() async throws {
    settings[.afterCaptureActions] = [.showThumbnail, .copy, .save]
    folders.isFull = true
    let closing = closeDuringCopying()

    await cropt.capture()
    await closing.task?.value

    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(cropt.user.messages.map(\.title) == ["Cropt could not save the capture"])
  }

  @Test("Closing the Thumbnail while the copy runs closes it when everything worked")
  func closeDuringCopyThatWorks() async throws {
    settings[.afterCaptureActions] = [.showThumbnail, .copy]
    let closing = closeDuringCopying()

    await cropt.capture()
    await closing.task?.value

    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.clipboard.png != nil)
  }

  private final class Closing { var task: Task<Void, Never>? }

  /// The user clicks Close while the copy runs.
  private func closeDuringCopying() -> Closing {
    let closing = Closing()
    cropt.clipboard.whileWriting = {
      guard let id = cropt.quickAccess.thumbnails.first?.id else { return }
      closing.task = Task { await cropt.controller.perform(.close, on: id) }
    }
    return closing
  }

  @Test("A click on Save while the copy runs does not write a second file")
  func saveDuringCopy() async throws {
    settings[.afterCaptureActions] = [.showThumbnail, .copy, .save]
    var saving: Task<Void, Never>?
    cropt.clipboard.whileWriting = {
      guard let id = cropt.quickAccess.thumbnails.first?.id else { return }
      saving = Task { await cropt.controller.perform(.save, on: id) }
    }

    await cropt.capture()
    await saving?.value

    #expect(folders.files.count == 1)
    #expect(newestButtons.contains("Saved"))
  }
}
