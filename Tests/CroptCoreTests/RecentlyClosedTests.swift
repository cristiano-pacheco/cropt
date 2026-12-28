import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Closing, Receipts and Recently Closed")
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
