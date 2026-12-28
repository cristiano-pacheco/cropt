import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Closing, Receipts and Recently Closed", .timeLimit(.minutes(1)))
struct RecentlyClosedTests {
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let cropt: InMemoryCropt
  private var controller: AppController { cropt.controller }

  init() throws {
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(
      screen: screen, temporaryFiles: disk, saveFolders: folders, closesAfterExport: true)
  }

  private var newest: Thumbnail.ID {
    get throws { try #require(cropt.quickAccess.thumbnails.last?.id) }
  }

  private var closedMenu: AppMenuItem? {
    controller.menuGroups.joined().first { $0.title == "Recently Closed" }
  }

  private func undo() async throws {
    let receipt = try #require(cropt.quickAccess.receipts.last)
    await controller.perform(.bringBack(receipt.id))
  }

  enum WayOut: CaseIterable { case copy, save, drop, close }

  @Test(
    "Each way out leaves its Receipt, which brings the Capture back", arguments: WayOut.allCases)
  func receipts(wayOut: WayOut) async throws {
    #expect(InMemoryCropt(closesAfterExport: true).controller.settings[.closesAfterExport])
    await cropt.capture()
    let id = try newest
    var texts = ("", "Bring Back")
    switch wayOut {
    case .copy:
      await controller.perform(.copy, on: id)
      texts.0 = "Copied"
    case .save:
      await controller.perform(.save, on: id)
      texts.0 = "Saved"
    case .drop:
      _ = try #require(controller.fileForDragging(id))
      #expect(cropt.quickAccess.thumbnails.count == 1, "Nobody took it yet")
      await controller.fileWasDropped(id)
      texts.0 = "Dropped"
    case .close:
      await controller.perform(.close, on: id)
      texts = ("Closed", "Undo")
    }

    #expect(cropt.quickAccess.thumbnails.isEmpty)
    let receipt = try #require(cropt.quickAccess.receipts.first)
    #expect((receipt.title, receipt.actionTitle) == texts)
    #expect(receipt.isSuccess == (wayOut != .close))
    #expect(!controller.needsTimeToQuit)

    try await undo()
    #expect(cropt.quickAccess.thumbnails.map(\.id) == [id])
    #expect(cropt.quickAccess.receipts.isEmpty)
    #expect(closedMenu == nil)
  }

  enum Place: CaseIterable { case editor, setAside, thumbnail }

  @Test("Both close with their edits, which come back as objects", arguments: Place.allCases)
  func editsComeBack(place: Place) async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 40))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 25, y: 25))
    switch place {
    case .editor:
      await controller.perform(.copy, in: editor)
    case .setAside:
      await controller.editor(editor, hasFocus: false)
      await controller.perform(.close, on: try newest)
    case .thumbnail:
      await controller.perform(.close, in: editor)
      await controller.perform(.close, on: try newest)
    }
    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.quickAccess.thumbnails.isEmpty)

    try await undo()

    #expect(cropt.quickAccess.thumbnails.first?.preview != nil)
    let again = try await cropt.editNewestThumbnail()
    #expect(again.content.annotations.count == 1)
  }

  @Test("A Redaction that comes back has the same colours")
  func sameColors() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "b")
    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 70, y: 40))
    await controller.perform(.copy, in: editor)
    let first = try KnownImage.rows(of: KnownImage.decode(try #require(cropt.clipboard.png)))

    try await undo()
    let again = try await cropt.editNewestThumbnail()
    again.chooseTool(withKey: "l")
    again.drag(from: CGPoint(x: 80, y: 45), to: CGPoint(x: 95, y: 45))
    await controller.perform(.copy, in: again)

    let second = try KnownImage.rows(of: KnownImage.decode(try #require(cropt.clipboard.png)))
    #expect(second != first)
    #expect(second[10..<40].map { $0[10..<70] } == first[10..<40].map { $0[10..<70] })
  }

  @Test("What fails or is cancelled closes nothing")
  func failures() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    cropt.clipboard.refusesWrites = true
    folders.isFull = true

    await controller.perform(.copy, in: editor)
    await controller.perform(.save, in: editor)

    #expect(cropt.editorWindows.open.count == 1)
    #expect(cropt.quickAccess.receipts.isEmpty)
  }

  @Test("Edits made during a slow save keep both open")
  func editDuringSave() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    folders.whileWriting = { editor.chooseCropRatio(.wide) }

    await controller.perform(.save, in: editor)

    #expect(cropt.editorWindows.open.count == 1)
  }

  enum EditDuringSave: CaseIterable { case whileOpening, afterOpening }

  @Test(
    "Going to the Editor during a slow save keeps both, and no edit is lost",
    arguments: EditDuringSave.allCases)
  func editorDuringSave(moment: EditDuringSave) async throws {
    await cropt.capture()
    let id = try newest
    let (gate, endOfWrite) = AsyncStream.makeStream(of: Void.self)
    var isWriting = false
    folders.whileWriting = {
      isWriting = true
      for await _ in gate { break }
    }
    let save = Task { await controller.perform(.save, on: id) }
    while !isWriting { await Task.yield() }
    let edit = Task { await controller.perform(.edit, on: id) }
    while !cropt.quickAccess.thumbnails.isEmpty { await Task.yield() }
    if moment == .afterOpening { await edit.value }
    endOfWrite.yield()
    await save.value
    await edit.value

    let editor = try #require(cropt.editorWindows.open.last)
    #expect(cropt.quickAccess.receipts.isEmpty)
    #expect(!controller.needsTimeToQuit, "The save worked")
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 1, y: 1), to: CGPoint(x: 8, y: 8))
    #expect(controller.needsTimeToQuit, "Quitting asks about the edits")
    await controller.perform(.copy, in: editor)
    #expect(cropt.clipboard.png != nil)
    #expect(cropt.editorWindows.open.isEmpty, "The next copy closes both")
  }

  @Test("Going back to an open Editor during a slow save keeps its window")
  func returnDuringSave() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    await controller.editor(editor, hasFocus: false)
    folders.whileWriting = { await controller.editor(editor, hasFocus: true) }

    await controller.perform(.save, on: try newest)

    #expect(cropt.editorWindows.open.count == 1)
    #expect(editor.confirmed == .save)
  }

  @Test(
    "A copy or save that ends during a drag closes only after the drag", arguments: [false, true])
  func endsDuringDrag(isTaken: Bool) async throws {
    await cropt.capture()
    let id = try newest
    var dragged: URL?
    cropt.clipboard.whileWriting = { dragged = controller.fileForDragging(id) }
    await controller.perform(.copy, on: id)

    let file = try #require(dragged)
    #expect(disk.files[file] != nil, "The other app can still take the file")
    #expect(cropt.quickAccess.thumbnails.count == 1)

    if isTaken {
      await controller.fileWasDropped(id)
    } else {
      await controller.dragWasCancelled(id)
    }
    #expect(cropt.quickAccess.receipts.map(\.title) == [isTaken ? "Dropped" : "Copied"])
    #expect((disk.files[file] != nil) == isTaken)
  }

  @Test(
    "Save All and Close All keep a Thumbnail while its image is dragged",
    arguments: [ThumbnailAction.saveAll, .closeAll])
  func allDuringDrag(action: ThumbnailAction) async throws {
    for _ in 1...2 { await cropt.capture() }
    let (first, second) = (cropt.quickAccess.thumbnails[0].id, try newest)
    // Saved already, so Save All only has to close it.
    await controller.perform(.save, on: second, invertsClosing: true)
    let file = try #require(controller.fileForDragging(second))

    await controller.perform(action, on: first)

    #expect(cropt.quickAccess.thumbnails.map(\.id) == [second])
    #expect(disk.files[file] != nil)
    await controller.dragWasCancelled(second)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(disk.files.isEmpty)
  }

  @Test("Save All leaves an Editor open that the user went to in the meantime")
  func editDuringSaveAll() async throws {
    for _ in 1...2 { await cropt.capture() }
    let (first, second) = (cropt.quickAccess.thumbnails[0].id, try newest)
    var hasEdited = false
    folders.whileWriting = {
      guard !hasEdited else { return }
      hasEdited = true
      await controller.perform(.edit, on: second)
      guard let editor = cropt.editorWindows.open.last else { return }
      editor.chooseCropRatio(.wide)
      await controller.editor(editor, hasFocus: false)
    }

    await controller.perform(.saveAll, on: first)

    #expect(folders.files.count == 2)
    #expect(cropt.editorWindows.open.count == 1)
    #expect(cropt.quickAccess.thumbnails.map(\.id) == [second])
  }

  @Test("Save All waits for a save that runs already, and goes on")
  func saveAllDuringSave() async throws {
    for _ in 1...2 { await cropt.capture() }
    let first = cropt.quickAccess.thumbnails[0].id
    var all: Task<Void, Never>?
    folders.whileWriting = {
      guard all == nil else { return }
      all = Task { await controller.perform(.saveAll, on: first) }
      for _ in 0..<50 { await Task.yield() }
    }

    await controller.perform(.save, on: first)
    await all?.value

    #expect(folders.files.count == 2)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  @Test("Undo of Close All brings back all that its Receipt offers, also after closing another")
  func undoCloseAllAfterAnother() async throws {
    for _ in 1...5 { await cropt.capture() }
    let ids = cropt.quickAccess.thumbnails.map(\.id)
    await controller.perform(.closeAll, on: ids[0])
    #expect(cropt.user.messages.isEmpty, "Nothing is lost, so nothing is asked")
    for _ in 1...2 {
      await cropt.capture()
      await controller.perform(.close, on: try newest)
    }

    let receipt = try #require(cropt.quickAccess.receipts.first { $0.title == "Closed 5" })
    for id in receipt.captures { await controller.perform(.bringBack(id)) }

    #expect(cropt.quickAccess.thumbnails.map(\.id) == ids)
  }

  @Test("Once the Receipt of Close All has left, only the five newest stay")
  func limitAfterCloseAll() async throws {
    for _ in 1...5 { await cropt.capture() }
    await controller.perform(.closeAll, on: try newest)
    await cropt.capture()
    await controller.perform(.close, on: try newest)
    #expect(closedMenu?.submenu.count == 7, "All six, and Clear")

    await cropt.clock.advance(by: 6)

    #expect(closedMenu?.submenu.count == 6)
  }

  @Test(
    "Save and Save All during a slow After-Capture save close the Thumbnail once it worked",
    arguments: [ThumbnailAction.save, .saveAll], [true, false])
  func saveDuringAfterCaptureSave(action: ThumbnailAction, saveWorks: Bool) async throws {
    controller.settings[.afterCaptureActions] = [.showThumbnail, .save]
    var click: Task<Void, Never>?
    folders.whileWriting = {
      guard click == nil, let id = cropt.quickAccess.thumbnails.first?.id else { return }
      click = Task { await controller.perform(action, on: id) }
      for _ in 0..<50 { await Task.yield() }
      folders.isFull = !saveWorks
    }

    await cropt.capture()
    await click?.value

    #expect(folders.files.count == (saveWorks ? 1 : 0))
    #expect(cropt.quickAccess.receipts.map(\.title) == (saveWorks ? ["Saved"] : []))
    #expect(cropt.quickAccess.thumbnails.count == (saveWorks ? 0 : 1))
  }

  @Test("Close All closes every Editor at once, and not one that the user opens again")
  func editAfterUndoOfCloseAll() async throws {
    for _ in 1...2 {
      await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
      let editor = try await cropt.editNewestThumbnail()
      editor.chooseTool(withKey: "p")
      // Long strokes, so the pictures take a while.
      for _ in 1...10 {
        editor.drag(along: (0..<400).map { CGPoint(x: ($0 * 37) % 100, y: ($0 * 61) % 50) })
      }
      await controller.editor(editor, hasFocus: false)
    }
    let ids = cropt.quickAccess.thumbnails.map(\.id)

    let closing = Task { await controller.perform(.closeAll, on: ids[0]) }
    while cropt.quickAccess.receipts.isEmpty { await Task.yield() }
    #expect(cropt.editorWindows.open.isEmpty)
    for id in ids { await controller.perform(.bringBack(id)) }
    await controller.perform(.edit, on: ids[1])
    await closing.value

    let editor = try #require(cropt.editorWindows.open.first)
    #expect(cropt.editorWindows.open.count == 1, "The user works in it")
    #expect(editor.content.annotations.count == 10)
    #expect(cropt.quickAccess.thumbnails.map(\.id) == [ids[0]])
    #expect(cropt.quickAccess.thumbnails.first?.preview != nil)
  }

  @Test("A drop after another edit closes nothing, and no button says that it worked")
  func dropAfterEdit() async throws {
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    _ = try #require(controller.fileForDragging(from: editor))
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 1, y: 1), to: CGPoint(x: 8, y: 8))

    await controller.fileWasDropped(from: editor)

    #expect(cropt.editorWindows.open.count == 1)
    #expect(editor.confirmed == nil)
  }

  @Test(
    "A copy during a slow After-Capture save closes the Thumbnail once the save worked",
    arguments: [true, false])
  func copyDuringAfterCaptureSave(saveWorks: Bool) async throws {
    controller.settings[.afterCaptureActions] = [.showThumbnail, .save]
    folders.whileWriting = {
      guard let id = cropt.quickAccess.thumbnails.first?.id else { return }
      await controller.perform(.copy, on: id)
      #expect(cropt.quickAccess.thumbnails.first?.confirmed == .copy)
      folders.isFull = !saveWorks
    }

    await cropt.capture()

    #expect(cropt.quickAccess.receipts.map(\.title) == (saveWorks ? ["Copied"] : []))
    #expect(cropt.quickAccess.thumbnails.count == (saveWorks ? 0 : 1))
  }

  @Test("A Receipt under the pointer leaves with its Capture when the hour is over")
  func receiptOfGoneCapture() async throws {
    await cropt.capture()
    let id = try newest
    await controller.perform(.close, on: id)
    controller.holdReceipt(id, isHeld: true)

    await cropt.clock.advance(by: 3601)

    #expect(cropt.quickAccess.receipts.isEmpty)
    #expect(closedMenu == nil)
  }

  @Test("After-Capture copies and saves do not close the Thumbnail")
  func afterCapture() async throws {
    controller.settings[.afterCaptureActions] = [.showThumbnail, .copy, .save]
    await cropt.capture()

    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(cropt.quickAccess.receipts.isEmpty)
  }

  @Test("A Receipt keeps its place for 6 seconds, and waits while the pointer is over it")
  func receiptTime() async throws {
    for _ in 1...3 { await cropt.capture() }
    let middle = cropt.quickAccess.thumbnails[1].id
    await controller.perform(.close, on: middle)
    #expect(cropt.quickAccess.items.map(\.id).firstIndex(of: middle) == 1)

    await cropt.clock.advance(by: 4)
    controller.holdReceipt(middle, isHeld: true)
    await cropt.clock.advance(by: 60)
    #expect(cropt.quickAccess.items.count == 3)

    controller.holdReceipt(middle, isHeld: false)
    await cropt.clock.advance(by: 1)
    #expect(cropt.quickAccess.items.count == 3)
    await cropt.clock.advance(by: 1)
    #expect(cropt.quickAccess.items.count == 2)

    await controller.perform(.bringBack(middle))
    #expect(cropt.quickAccess.thumbnails.map(\.id).firstIndex(of: middle) == 1)
  }

  @Test("The menu keeps the five newest for an hour, with the time and the size")
  func menu() async throws {
    #expect(closedMenu == nil)
    for width in 11...17 {
      await cropt.capture(CGRect(x: 0, y: 0, width: width, height: 10))
      await controller.perform(.close, on: try newest)
      await cropt.clock.advance(by: 6)
    }

    let items = try #require(closedMenu?.submenu)
    #expect(
      items.map(\.title) == [
        "14:05 – 17 × 10", "14:05 – 16 × 10", "14:05 – 15 × 10", "14:05 – 14 × 10",
        "14:05 – 13 × 10", "Clear Recently Closed",
      ])
    #expect(items.first?.picture?.width == 17)
    #expect(!controller.needsTimeToQuit)

    await controller.perform(try #require(items[1].command))
    #expect(cropt.quickAccess.thumbnails.map(\.preview?.width) == [16])

    await cropt.clock.advance(by: 3576)
    #expect(closedMenu?.submenu.count == 3, "Two are left, and Clear")
    await controller.perform(.clearRecentlyClosed)
    #expect(closedMenu == nil)
  }

  @Test("A copied file stays while the clipboard offers it, also after the Capture is gone")
  func copiedFile() async throws {
    controller.settings[.copyMode] = .file
    await cropt.capture()
    await controller.perform(.copy, on: try newest)
    await controller.perform(.clearRecentlyClosed)
    #expect(disk.files.count == 1)

    cropt.clipboard.replaceFromAnotherApp()
    await cropt.capture()
    #expect(disk.files.isEmpty)
  }

  @Test("With the setting off, the button confirms for a moment. ⌥ does the opposite once")
  func staysOpen() async throws {
    controller.settings[.closesAfterExport] = false
    await cropt.capture()
    await controller.perform(.copy, on: try newest)
    #expect(cropt.quickAccess.thumbnails.first?.buttons.first?.title == "Copied")
    await cropt.clock.advance(by: 1.5)
    #expect(cropt.quickAccess.thumbnails.first?.buttons.first?.title == "Copy")

    let editor = try await cropt.editNewestThumbnail()
    await controller.perform(.save, in: editor)
    #expect(editor.confirmed == .save)
    await cropt.clock.advance(by: 1.5)
    #expect(editor.confirmed == nil)

    await controller.perform(.save, in: editor, invertsClosing: true)
    #expect(cropt.editorWindows.open.isEmpty)
    #expect(cropt.quickAccess.receipts.map(\.title) == ["Saved"])
    try await undo()
    controller.settings[.closesAfterExport] = true
    await controller.perform(.copy, on: try newest, invertsClosing: true)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }
}
