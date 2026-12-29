import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("Picture, badge and menu of a Thumbnail")
struct ThumbnailPictureTests {
  private let card = CGSize(width: 216, height: 152)
  private let folders = InMemorySaveFolders()

  private func makeCropt(
    width: Int = 100, height: Int = 50, closesAfterExport: Bool = false
  ) throws -> InMemoryCropt {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let image = try KnownImage.make(width: width, height: height, filledWith: white, in: space)
    return InMemoryCropt(
      screen: InMemoryScreen(images: [1: image]),
      saveFolders: folders, closesAfterExport: closesAfterExport)
  }

  private func thumbnail(width: Int, height: Int) async throws -> Thumbnail {
    let cropt = try makeCropt(width: width, height: height)
    let size = CGSize(width: width, height: height)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))
    return try #require(cropt.quickAccess.thumbnails.first)
  }

  @Test("An image of about the same shape fills the card, with its middle in the middle")
  func fills() async throws {
    let wide = try await thumbnail(width: 1000, height: 600)
    let frame = wide.pictureFrame(on: card)

    #expect(frame.contains(CGRect(origin: .zero, size: card).insetBy(dx: 0.5, dy: 0.5)))
    #expect(abs(frame.midX - card.width / 2) <= 1)
    #expect(wide.badge == nil)
  }

  @Test("A tall image shows its top and says how large it is")
  func tall() async throws {
    let tall = try await thumbnail(width: 600, height: 3000)
    let frame = tall.pictureFrame(on: card)

    #expect(frame.minY == 0)
    #expect(abs(frame.width - card.width) < 1)
    #expect(tall.badge == .size("600 × 3000"))
    let preview = try #require(tall.preview)
    #expect(preview.width > 580, "Sharp, although the whole image is five times as tall")
  }

  @Test("A wide image shows its left side")
  func wide() async throws {
    let wide = try await thumbnail(width: 3000, height: 400)
    let frame = wide.pictureFrame(on: card)

    #expect(frame.minX == 0)
    #expect(frame.maxX >= card.width)
    #expect(wide.badge == .size("3000 × 400"))
  }

  @Test("A small image keeps its size in the middle")
  func small() async throws {
    let small = try await thumbnail(width: 40, height: 20)

    #expect(small.pictureFrame(on: card) == CGRect(x: 88, y: 66, width: 40, height: 20))
    #expect(small.badge == nil)
  }

  @Test("The badge says that the image is edited, also while the Editor is open")
  func edited() async throws {
    let cropt = try makeCropt()
    await cropt.capture()
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 25, y: 25))

    await cropt.controller.editor(editor, hasFocus: false)
    #expect(cropt.quickAccess.thumbnails.first?.badge == .edited)
    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.quickAccess.thumbnails.first?.badge == .edited)
  }

  @Test("Save All saves each Capture once and closes them")
  func saveAll() async throws {
    let cropt = try makeCropt()
    for _ in 1...3 { await cropt.capture() }
    let ids = cropt.quickAccess.thumbnails.map(\.id)
    await cropt.controller.perform(.save, on: ids[0])
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 25, y: 25))
    await cropt.controller.editor(editor, hasFocus: false)
    cropt.controller.settings[.closesAfterExport] = true

    await cropt.controller.perform(.saveAll, on: ids[1])

    #expect(folders.files.count == 3)
    #expect(cropt.quickAccess.receipts.map(\.title) == ["Saved", "Saved", "Saved"])
    #expect(cropt.editorWindows.open.isEmpty)
  }

  @Test("Save All stops at the first failure and closes nothing")
  func saveAllFails() async throws {
    let cropt = try makeCropt(closesAfterExport: true)
    for _ in 1...3 { await cropt.capture() }
    folders.isFull = true

    await cropt.controller.perform(.saveAll, on: cropt.quickAccess.thumbnails[0].id)

    #expect(cropt.quickAccess.thumbnails.count == 3)
    #expect(cropt.user.messages.count == 1)
  }

  @Test("Close All closes up to five at once, and one Undo brings them back")
  func closeAll() async throws {
    let cropt = try makeCropt()
    for _ in 1...5 { await cropt.capture() }
    let ids = cropt.quickAccess.thumbnails.map(\.id)

    await cropt.controller.perform(.closeAll, on: ids[2])

    #expect(cropt.user.messages.isEmpty)
    #expect(cropt.quickAccess.items.count == 1)
    let receipt = try #require(cropt.quickAccess.receipts.first)
    #expect(receipt.title == "Closed 5")
    #expect(receipt.actionTitle == "Undo")
    for id in receipt.captures { await cropt.controller.perform(.bringBack(id)) }
    #expect(cropt.quickAccess.thumbnails.map(\.id) == ids)
    #expect(cropt.quickAccess.receipts.isEmpty)
  }

  @Test("Close All asks above five, and can bring the last five back")
  func closeMany() async throws {
    let cropt = try makeCropt()
    for _ in 1...7 { await cropt.capture() }
    let ids = cropt.quickAccess.thumbnails.map(\.id)

    cropt.user.acceptsMessages = false
    await cropt.controller.perform(.closeAll, on: ids[0])
    #expect(cropt.user.messages.map(\.title) == ["Close all 7 captures?"])
    #expect(cropt.quickAccess.thumbnails.count == 7)

    cropt.user.acceptsMessages = true
    await cropt.controller.perform(.closeAll, on: ids[0])
    let receipt = try #require(cropt.quickAccess.receipts.first)
    #expect(receipt.title == "Closed 7")
    for id in receipt.captures { await cropt.controller.perform(.bringBack(id)) }
    #expect(cropt.quickAccess.thumbnails.map(\.id) == Array(ids.suffix(5)))
  }

  @Test("The menu has every action, with those for all Thumbnails apart")
  func menu() {
    #expect(
      Thumbnail.menu.map { $0.map(\.title) } == [
        ["Copy", "Edit", "Save", "Pin", "Add to Board"],
        ["Save All", "Add All to Board", "Close All"], ["Close"],
      ])
  }
}
