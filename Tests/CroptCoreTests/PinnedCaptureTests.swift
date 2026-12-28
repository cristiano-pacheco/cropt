import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("A Pin and its Capture")
struct PinnedCaptureTests {
  private let folders = InMemorySaveFolders()
  private let cropt: InMemoryCropt
  private var controller: AppController { cropt.controller }

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)]),
      saveFolders: folders, closesAfterExport: true)
  }

  private var pin: Pin { get throws { try #require(cropt.pins.pins.last) } }

  /// Captures and pins, and leaves the Capture only in the Pin or also in its Thumbnail.
  private func pinCapture(onlyThere: Bool = true) async throws {
    if onlyThere {
      controller.settings[.afterCaptureActions] = [.pin]
      await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    } else {
      await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
      await controller.perform(.pin, on: try #require(cropt.quickAccess.thumbnails.last).id)
    }
  }

  private func undo() async throws {
    let receipt = try #require(cropt.quickAccess.receipts.last)
    for id in receipt.captures { await controller.perform(.bringBack(id)) }
  }

  @Test("Copy and Save from a Pin keep it, and Copy says that it worked for a moment")
  func copyAndSave() async throws {
    try await pinCapture(onlyThere: false)
    let id = try pin.id

    await controller.perform(.copy, on: id)
    #expect(try pin.confirmed == .copy)
    #expect(try KnownImage.decode(try #require(cropt.clipboard.png)).width == 40)
    await cropt.clock.advance(by: 1.5)
    #expect(try pin.confirmed == nil)

    await controller.perform(.save, on: id)
    #expect(folders.files.count == 1)
    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(!controller.needsTimeToQuit)
  }

  @Test("Edit from a Pin opens the one Editor of its Capture", arguments: [true, false])
  func edit(onlyThere: Bool) async throws {
    try await pinCapture(onlyThere: onlyThere)
    let id = try pin.id

    await controller.perform(.edit, on: id)
    await controller.perform(.edit, on: id)

    #expect(cropt.editorWindows.open.count == 1)
    let editor = try #require(cropt.editorWindows.open.first)
    await controller.perform(.close, in: editor)
    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(cropt.pins.pins.count == 1)
  }

  @Test("Edit from a Pin whose Thumbnail is closed brings the edits back, however long ago")
  func editClosed() async throws {
    try await pinCapture(onlyThere: false)
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 25, y: 25))
    await controller.perform(.close, in: editor)
    await controller.perform(.close, on: try #require(cropt.quickAccess.thumbnails.last).id)
    await controller.perform(.clearRecentlyClosed)

    await controller.perform(.edit, on: try pin.id)

    #expect(cropt.editorWindows.open.last?.content.annotations.count == 1)
  }

  @Test("Closing the last place of a Capture leaves a Receipt, and Undo brings the Capture back")
  func lastPlace() async throws {
    try await pinCapture()
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.quickAccess.receipts.isEmpty)

    await controller.perform(.close, on: try pin.id)

    #expect(cropt.pins.pins.isEmpty)
    #expect(cropt.quickAccess.receipts.map(\.title) == ["Closed"])
    try await undo()
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("Closing a Pin says nothing while its Capture is in the Thumbnail or in another Pin")
  func otherPlaces() async throws {
    try await pinCapture(onlyThere: false)
    let thumbnail = try #require(cropt.quickAccess.thumbnails.last).id
    await controller.perform(.pin, on: thumbnail)
    await controller.perform(.close, on: try pin.id)
    #expect(cropt.quickAccess.items.count == 1)
    #expect(cropt.quickAccess.receipts.isEmpty)

    await controller.perform(.close, on: thumbnail)
    await cropt.clock.advance(by: 6)
    #expect(cropt.quickAccess.items.isEmpty)
    await controller.perform(.close, on: try pin.id)
    #expect(cropt.quickAccess.receipts.map(\.title) == ["Closed"])
  }

  @Test("Close All Pins leaves one Receipt, and asks above five")
  func closeAll() async throws {
    for _ in 1...6 { try await pinCapture() }

    await controller.perform(.closeAll, on: try pin.id)
    #expect(cropt.user.messages.map(\.title) == ["Close all 6 captures?"])
    #expect(cropt.pins.pins.count == 6)

    cropt.user.acceptsMessages = true
    await controller.perform(.closeAll, on: try pin.id)
    #expect(cropt.pins.pins.isEmpty)
    #expect(cropt.quickAccess.receipts.map(\.title) == ["Closed 6"])
    try await undo()
    #expect(cropt.quickAccess.thumbnails.count == 5)
  }

  @Test("A Pin of an edited image never gives out the original")
  func editedImage() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    await controller.perform(.copy, on: try #require(cropt.quickAccess.thumbnails.last).id)
    let original = try KnownImage.rows(
      of: KnownImage.decode(try #require(cropt.clipboard.png)))
    try await undo()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "b")
    editor.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 35, y: 35))
    await controller.editor(editor, hasFocus: false)
    await controller.perform(.pin, on: try #require(cropt.quickAccess.thumbnails.last).id)

    await controller.perform(.copy, on: try pin.id)
    let copied = try KnownImage.rows(of: KnownImage.decode(try #require(cropt.clipboard.png)))
    #expect(copied != original)
    #expect(copied == (try KnownImage.rows(of: pin.image)))

    await controller.perform(.save, on: try pin.id)
    let file = try #require(folders.files.values.first)
    #expect(try KnownImage.rows(of: KnownImage.decode(file)) == copied)
  }

  @Test("The last Pin closes only after its save worked", arguments: [true, false])
  func closeDuringSave(works: Bool) async throws {
    try await pinCapture()
    let id = try pin.id
    folders.isFull = !works
    folders.whileWriting = { [controller, cropt] in
      await controller.perform(.close, on: id)
      #expect(cropt.pins.pins.count == 1, "Nothing else has the Capture yet")
    }

    await controller.perform(.save, on: id)

    #expect(cropt.pins.pins.isEmpty == works)
    #expect(cropt.quickAccess.receipts.count == (works ? 1 : 0))
  }

  @Test("Edit during a save from the same Pin opens an Editor that has its Capture")
  func editDuringSave() async throws {
    try await pinCapture()
    let id = try pin.id
    folders.whileWriting = { [controller] in
      await controller.perform(.close, on: id)
      await controller.perform(.edit, on: id)
    }

    await controller.perform(.save, on: id)

    #expect(cropt.pins.pins.count == 1, "Edit takes back the click on Close")
    #expect(cropt.quickAccess.receipts.isEmpty)
    let editor = try #require(cropt.editorWindows.open.first)
    await controller.perform(.copy, in: editor)
    #expect(cropt.clipboard.png != nil)
  }

  @Test(
    "Edit from a Pin during a save from the Thumbnail keeps both, and no edit is lost")
  func editDuringSaveFromThumbnail() async throws {
    try await pinCapture(onlyThere: false)
    let id = try #require(cropt.quickAccess.thumbnails.last).id
    let pin = try pin.id
    var edit: Task<Void, Never>?
    folders.whileWriting = { [controller] in
      edit = Task { await controller.perform(.edit, on: pin) }
      while !cropt.quickAccess.thumbnails.isEmpty { await Task.yield() }
    }

    await controller.perform(.save, on: id)
    await edit?.value

    let editor = try #require(cropt.editorWindows.open.last)
    #expect(cropt.quickAccess.receipts.isEmpty)
    editor.chooseCropRatio(.wide)
    #expect(controller.needsTimeToQuit, "Quitting asks about the edits")
    folders.whileWriting = nil
    await controller.perform(.copy, in: editor)
    #expect(cropt.editorWindows.open.isEmpty, "The next copy closes both")
  }

  @Test("A second click on Save writes no second file, also when a Pin saves meanwhile")
  func saveTwiceBesidePin() async throws {
    try await pinCapture(onlyThere: false)
    let pin = try pin.id
    let id = try #require(cropt.quickAccess.thumbnails.last).id
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseCropRatio(.wide)
    await controller.perform(.close, in: editor)
    var clicks: [Task<Void, Never>] = []
    folders.whileWriting = { [controller] in
      guard clicks.isEmpty else { return }
      clicks.append(Task { await controller.perform(.save, on: pin) })
      for _ in 0..<50 { await Task.yield() }
      clicks.append(Task { await controller.perform(.save, on: id) })
      for _ in 0..<50 { await Task.yield() }
    }

    await controller.perform(.save, on: id)
    for click in clicks { await click.value }

    #expect(folders.files.count == 2, "One of the Thumbnail and one of the Pin")
  }

  @Test("Closing the Thumbnail during a save from its Pin closes it once the save worked")
  func closeDuringPinSave() async throws {
    try await pinCapture(onlyThere: false)
    let id = try #require(cropt.quickAccess.thumbnails.last).id
    folders.whileWriting = { [controller] in
      await controller.perform(.close, on: id)
      #expect(cropt.quickAccess.thumbnails.count == 1)
    }

    await controller.perform(.save, on: try pin.id)

    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.pins.pins.count == 1)
  }

  @Test("When saving a pinned Capture fails after the capture, its Thumbnail appears once")
  func afterCaptureFails() async throws {
    controller.settings[.afterCaptureActions] = [.pin, .save]
    folders.isFull = true
    await cropt.capture()

    #expect(cropt.pins.pins.count == 1)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }
}
