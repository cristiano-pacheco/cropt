import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Captures from Quick Access on the Board")
struct BoardCaptureTests {
  nonisolated static let ways: [ThumbnailAction] = [.addToBoard, .addAllToBoard]
  nonisolated static let hidingMarks: [AnnotationChoice.Option] = [.pixelate, .blur]

  private let magenta = KnownImage.Pixel(red: 255, green: 0, blue: 255)
  private let green = KnownImage.Pixel(red: 0, green: 255, blue: 0)
  private let hidden = CGRect(x: 30, y: 20, width: 60, height: 40)

  /// 120 × 80 pixels: white, and at `hidden` a secret whose two colours are nowhere else.
  private func secret() throws -> CGImage {
    var bytes = Data()
    for row in 0..<80 {
      for column in 0..<120 {
        let isSecret = hidden.contains(CGPoint(x: column, y: row))
        bytes.append(
          contentsOf: !isSecret
            ? [255, 255, 255, 255]
            : (row + column).isMultiple(of: 2) ? [255, 0, 255, 255] : [0, 255, 0, 255])
      }
    }
    return try KnownImage.make(width: 120, height: 80, bytes: NSData(data: bytes))
  }

  /// A Cropt with one Capture of the secret, open in an Editor.
  private func openSecret() async throws -> (cropt: InMemoryCropt, editor: Editor) {
    let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: try secret()]))
    return (cropt, try await cropt.edit(width: 120, height: 80))
  }

  private func hide(in editor: Editor, by method: AnnotationChoice.Option = .pixelate) {
    #expect(editor.chooseTool(withKey: "b"))
    editor.restyle { $0[.method] = method }
    editor.drag(from: hidden.origin, to: CGPoint(x: hidden.maxX, y: hidden.maxY))
  }

  /// A Cropt whose display shows a known image, with one Capture for each of `widths`.
  private func capture(widths: [Int], closesAfterExport: Bool = false) async throws -> InMemoryCropt
  {
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)]),
      closesAfterExport: closesAfterExport)
    for width in widths { await cropt.capture(CGRect(x: 0, y: 0, width: width, height: 40)) }
    return cropt
  }

  private func widthsOnBoard(of cropt: InMemoryCropt) -> [Int] {
    cropt.controller.board.scene.pictures.map(\.flat.width)
  }

  /// Whether the Board has `count` images, and nothing of the secret in them or in what leaves it.
  private func isSafe(_ cropt: InMemoryCropt, with count: Int = 1) async throws -> Bool {
    let pictures = cropt.controller.board.scene.pictures
    try #require(pictures.count == count)
    let images = pictures.map(\.flat) + [try await cropt.copyBoard()]
    return try images.allSatisfy { image in
      try !KnownImage.rows(of: image).joined().contains { pixel in
        [magenta, green].contains { color in
          abs(Int(pixel.red) - Int(color.red)) <= 50
            && abs(Int(pixel.green) - Int(color.green)) <= 50
            && abs(Int(pixel.blue) - Int(color.blue)) <= 50
        }
      }
    }
  }

  // MARK: Safety

  @Test("The search for the secret finds it when nothing hides it")
  func secretIsFound() async throws {
    let (cropt, _) = try await openSecret()
    await cropt.controller.perform(.addAllToBoard)
    #expect(try await !isSafe(cropt))
  }

  @Test(
    "No pixel beneath a Redaction reaches the Board, from an open or a closed Editor",
    arguments: hidingMarks)
  func redaction(method: AnnotationChoice.Option) async throws {
    let (cropt, editor) = try await openSecret()
    hide(in: editor, by: method)

    await cropt.controller.perform(.addAllToBoard)
    #expect(try await isSafe(cropt))
    let id = try #require(await thumbnailAfterLeaving(editor, in: cropt))
    await cropt.controller.perform(.addToBoard, on: id)
    await cropt.controller.perform(.close, in: editor)
    await cropt.controller.perform(.addAllToBoard, on: id)
    await cropt.controller.dropOnBoard(id)

    #expect(try await isSafe(cropt, with: 4))
  }

  private func thumbnailAfterLeaving(
    _ editor: Editor, in cropt: InMemoryCropt
  ) async -> Thumbnail.ID? {
    await cropt.controller.editor(editor, hasFocus: false)
    return cropt.quickAccess.thumbnails.last?.id
  }

  @Test("Nothing outside the crop reaches the Board")
  func cropped() async throws {
    let (cropt, editor) = try await openSecret()
    editor.choose(.crop)
    editor.drag(from: CGPoint(x: 10, y: 64), to: CGPoint(x: 110, y: 76))
    editor.choose(.select)

    await cropt.controller.perform(.addAllToBoard)

    #expect(cropt.controller.board.scene.pictures.first?.flat.height == 12)
    #expect(try await isSafe(cropt))
  }

  @Test("No pixel beneath a Filled Rectangle reaches the Board")
  func filled() async throws {
    let (cropt, editor) = try await openSecret()
    #expect(editor.chooseTool(withKey: "f"))
    editor.drag(from: hidden.origin, to: CGPoint(x: hidden.maxX, y: hidden.maxY))
    await cropt.controller.perform(.addAllToBoard)
    #expect(try await isSafe(cropt))
  }

  @Test("While the edited image is being made, the Board does not get an older one")
  func duringPreparation() async throws {
    let (cropt, editor) = try await openSecret()
    // An image from before the Redaction exists already.
    await cropt.controller.perform(.copy, in: editor)
    hide(in: editor)

    let closing = Task { await cropt.controller.perform(.close, in: editor) }
    while !cropt.editorWindows.open.isEmpty { await Task.yield() }
    await cropt.controller.perform(.addAllToBoard)
    await closing.value

    #expect(try await isSafe(cropt))
  }

  // MARK: Adding

  @Test("All open Captures come to the Board, oldest first, and their Thumbnails stay")
  func all() async throws {
    let cropt = try await capture(widths: [20, 30, 40, 50], closesAfterExport: true)
    let ids = cropt.quickAccess.thumbnails.map(\.id)
    await cropt.controller.perform(.close, on: ids[1])

    await cropt.controller.perform(.addAllToBoard, on: ids[3])

    #expect(cropt.boardWindow.isInFront)
    #expect(widthsOnBoard(of: cropt) == [20, 40, 50])
    #expect(cropt.quickAccess.thumbnails.map(\.id) == [ids[0], ids[2], ids[3]])
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("The menu bar menu does the same, also for a Capture whose Editor has the keyboard")
  func fromMenuBar() async throws {
    let cropt = try await capture(widths: [20, 30])
    _ = try await cropt.editNewestThumbnail()
    let item = try #require(
      cropt.controller.menuGroups.joined().first { $0.title == "Add All Captures to Board" })

    await cropt.controller.perform(try #require(item.command))

    #expect(widthsOnBoard(of: cropt) == [20, 30])
    #expect(item.help == "Put copies of all open captures on the Board. The thumbnails stay.")
  }

  @Test("Without an open Capture, the menu bar menu does not offer it")
  func nothingToAdd() async throws {
    let cropt = try await capture(widths: [20])
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    await cropt.controller.perform(.close, on: id)
    #expect(!cropt.controller.menuGroups.joined().contains { $0.title.contains("to Board") })

    await cropt.controller.perform(.addAllToBoard)
    #expect(!cropt.boardWindow.isInFront)
  }

  @Test("Add to Board adds one Capture, and nothing counts as kept or closes", arguments: ways)
  func notKept(way: ThumbnailAction) async throws {
    let cropt = try await capture(widths: [20], closesAfterExport: true)
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)

    await cropt.controller.perform(way, on: id)

    #expect(widthsOnBoard(of: cropt) == [20])
    #expect(cropt.quickAccess.thumbnails.map(\.id) == [id])
    #expect(cropt.quickAccess.receipts.isEmpty)
    #expect(cropt.controller.needsTimeToQuit)
    cropt.user.acceptsMessages = false
    #expect(await !cropt.controller.mayQuit())
    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 1 capture and the Board?"])
  }

  @Test("A Thumbnail dropped on the Board stays, without a Receipt, and is not kept")
  func drop() async throws {
    let cropt = try await capture(widths: [20, 30], closesAfterExport: true)
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)

    _ = try #require(cropt.controller.fileForDragging(id))
    await cropt.controller.dropOnBoard(id)
    await cropt.controller.dragWasCancelled(id)

    #expect(widthsOnBoard(of: cropt) == [20])
    #expect(cropt.quickAccess.thumbnails.count == 2)
    #expect(cropt.quickAccess.receipts.isEmpty)
    cropt.user.acceptsMessages = false
    #expect(await !cropt.controller.mayQuit())
    #expect(cropt.user.messages.map(\.title) == ["Quit and lose 2 captures and the Board?"])
  }

  @Test("The Export options do not touch what comes to the Board")
  func options() async throws {
    let display = Display(id: 1, size: CGSize(width: 50, height: 25), scale: 2)
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)]))
    await cropt.capture(CGRect(x: 0, y: 0, width: 50, height: 25), on: display)
    cropt.controller.settings[.scalesTo1x] = true
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)

    _ = cropt.controller.fileForDragging(id)
    await cropt.controller.dropOnBoard(id)

    #expect(widthsOnBoard(of: cropt) == [100])
  }

  @Test("Editing or closing the Capture later changes nothing on the Board")
  func laterChanges() async throws {
    let cropt = try await capture(widths: [90])
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    await cropt.controller.perform(.addToBoard, on: id)
    let before = try await KnownImage.rows(of: cropt.copyBoard())

    let editor = try await cropt.editNewestThumbnail()
    #expect(editor.chooseTool(withKey: "f"))
    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 60, y: 35))
    #expect(try await KnownImage.rows(of: cropt.copyBoard()) == before)
    await cropt.controller.perform(.close, in: editor)
    await cropt.controller.perform(.close, on: id)
    await cropt.controller.perform(.clearRecentlyClosed)
    #expect(try await KnownImage.rows(of: cropt.copyBoard()) == before)
  }

  @Test("Captures from a 1x and a 2x display have the size they had on screen")
  func mixedDisplays() async throws {
    let sharp = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2)
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [
        1: try KnownImage.make(width: 100, height: 50),
        2: try KnownImage.make(width: 200, height: 100),
      ]))
    let area = CGRect(x: 0, y: 0, width: 60, height: 40)
    await cropt.capture(area)
    await cropt.capture(area, on: sharp)

    await cropt.controller.perform(.addAllToBoard)

    let pictures = cropt.controller.board.scene.pictures
    #expect(pictures.map(\.flat.width) == [60, 120])
    #expect(pictures.map(\.frame.size) == [area.size, area.size])
  }
}
