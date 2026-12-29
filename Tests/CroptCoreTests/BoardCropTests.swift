import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Cropping an image on the Board")
struct BoardCropTests {
  private let story = BoardStory()
  private var board: Board { story.board }

  private func addFree(_ sizes: [(Int, Int)] = [(200, 200), (200, 200)]) async throws {
    board.choose(.row)
    board.choose(.free)
    try await story.add(sizes)
  }

  private func frame(_ image: Int) -> CGRect { board.scene.pictures[image].frame }

  /// Starts the crop of an image, with the key of the tool.
  private func start(_ image: Int = 0) throws -> BoardCrop {
    board.select(board.scene.pictures[image].id)
    #expect(board.tools.chooseTool(withKey: "c"))
    return try #require(board.crop)
  }

  /// Crops an image to `area`, in its pixels, with the pointer.
  private func crop(_ image: Int = 0, to area: CGRect) throws {
    let crop = try start(image)
    draw(area, with: crop)
    crop.applyCrop()
  }

  private func draw(_ area: CGRect, with crop: BoardCrop) {
    _ = crop.press(at: area.origin, tolerance: 7)
    crop.drag(to: CGPoint(x: area.maxX, y: area.maxY), with: .command)
    crop.release()
  }

  private let part = CGRect(x: 60, y: 40, width: 100, height: 120)

  @Test("In Free, what is left and the other images stay where they are and as large")
  func free() async throws {
    try await addFree()
    let before = (frame(0), frame(1))

    try crop(to: part)

    #expect(frame(0) == part.offsetBy(dx: before.0.minX, dy: before.0.minY))
    #expect(frame(1) == before.1)
    #expect(board.crop == nil)
  }

  @Test("A resized image keeps its scale")
  func scale() async throws {
    try await addFree()
    board.select(board.scene.pictures[0].id)
    board.resizeSelection(by: 200, at: 0)
    let before = frame(0)

    try crop(to: part)

    #expect(frame(0).width == 200)
    #expect(frame(0).height == 240)
    #expect(frame(0).minX == before.minX + 120)
  }

  @Test("In a tidy layout the images line up again after the new proportions")
  func tidy() async throws {
    board.choose(.row)
    try await story.add([(200, 200), (200, 200)])

    #expect(try start().resizeCrop(toWidth: 100))
    board.applyCrop()

    #expect(frame(0).height == frame(1).height)
    #expect(abs(frame(0).width * 2 - frame(1).width) < 0.01)
    #expect(abs(frame(1).minX - frame(0).maxX - 24) < 0.01)
  }

  @Test("While the user crops, all of the image is there around what is left of it")
  func wholeImage() async throws {
    try await addFree()
    let before = frame(0)
    try crop(to: part)

    let crop = try start()

    #expect(crop.shownArea == CGRect(x: 0, y: 0, width: 200, height: 200))
    #expect(crop.content.crop == part)
    #expect(crop.frame == before)
  }

  @Test("A second crop brings back all that was cut")
  func again() async throws {
    try await addFree()
    let before = frame(0)
    try crop(to: part)

    try start().resetCrop()
    board.applyCrop()

    #expect(frame(0) == before)
    #expect(try await story.places()[0]?.size == CGSize(width: 200, height: 200))
  }

  @Test("All of a crop is one step to undo, with its own steps inside")
  func undo() async throws {
    try await addFree()
    let before = board.scene
    let crop = try start()
    #expect(!board.canUndo)
    draw(part, with: crop)
    crop.nudgeCrop(by: CGVector(dx: 5, dy: 0), at: 100)

    board.undo()
    #expect(crop.content.crop == part)
    board.redo()
    #expect(crop.content.crop.minX == 65)
    board.applyCrop()
    let after = board.scene
    board.undo()
    #expect(board.scene == before)
    board.redo()
    #expect(board.scene == after)
  }

  @Test("Escape ends the crop without a trace, and keeps the image selected")
  func cancel() async throws {
    try await addFree()
    let before = board.scene
    draw(part, with: try start())

    board.stepBack()

    #expect(board.crop == nil)
    #expect(board.scene == before)
    #expect(board.selection.count == 1)
    board.undo()
    #expect(board.scene.pictures.isEmpty)  // The step before was adding the images.
  }

  @Test("The Board has no crop without exactly one selected image")
  func onlyOneImage() async throws {
    try await addFree()
    board.stepBack()
    #expect(!board.summary.canCrop)
    #expect(!board.tools.chooseTool(withKey: "c"))
    board.selectAll()
    #expect(!board.summary.canCrop)
    #expect(!board.tools.chooseTool(withKey: "c"))
    board.select(board.scene.pictures[0].id)
    #expect(board.summary.canCrop)
  }

  @Test("Copying, another tool or a layout applies the crop")
  func otherWays() async throws {
    try await addFree()
    draw(part, with: try start())
    #expect(try await story.places()[0]?.size == part.size)

    let second = try start()
    second.resetCrop()
    draw(CGRect(x: 60, y: 60, width: 50, height: 50), with: second)
    #expect(board.tools.chooseTool(withKey: "r"))
    #expect(board.crop == nil)
    #expect(frame(0).size == CGSize(width: 50, height: 50))

    try start().resetCrop()
    board.choose(.column)
    #expect(board.crop == nil)
    #expect(frame(0).width == frame(1).width)
  }

  @Test("Images that arrive during a crop wait for its end")
  func arriving() async throws {
    try await addFree()
    let crop = try start()
    try await story.add([(50, 50)])
    #expect(board.scene.pictures.count == 2)

    crop.cancelCrop()
    while board.scene.pictures.count == 2 { await Task.yield() }

    #expect(board.scene.pictures.count == 3)
  }

  @Test("No cut pixel gets into the edges, also at another scale", arguments: [-73, 0, 91])
  func noLeak(wider: CGFloat) async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let drawing = unsafe CGContext(
      data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let context = try #require(drawing)
    context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
    context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
    context.fill(CGRect(x: 60, y: 40, width: 100, height: 120))
    board.choose(.free)
    try await story.cropt.addToBoard([ImageFile(try #require(context.makeImage()))])

    try crop(to: part)
    board.resizeSelection(by: wider, at: 0)

    // Red without blue is only in what was cut. White and shadows have as much of both.
    let rows = try KnownImage.rows(of: await story.cropt.copyBoard())
    #expect(rows.joined().contains { $0.blue > 200 && $0.red == 0 })
    #expect(!rows.joined().contains { Int($0.red) > Int($0.blue) + 2 })
  }

  @Test("Marks in what was cut are gone, and return with a wider crop. A caption beside does not.")
  func marks() async throws {
    try await addFree([(200, 200)])
    let origin = frame(0).origin
    func rectangle(_ x: CGFloat, _ y: CGFloat) {
      #expect(board.tools.chooseTool(withKey: "r"))
      board.press(at: CGPoint(x: origin.x + x, y: origin.y + y), zoom: 1)
      board.drag(to: CGPoint(x: origin.x + x + 30, y: origin.y + y + 30), zoom: 1)
      board.release()
    }
    rectangle(10, 160)
    rectangle(100, 60)
    rectangle(60, 220)
    #expect(board.scene.pictures[0].image.content.annotations.count == 3)

    try crop(to: CGRect(x: 60, y: 20, width: 120, height: 100))
    #expect(board.scene.pictures[0].image.content.annotations.count == 2)
    let hidden = CGPoint(x: origin.x + 10, y: origin.y + 175)
    #expect(!board.selectAnnotation(at: hidden, zoom: 1))

    try start().resetCrop()
    board.applyCrop()
    #expect(board.scene.pictures[0].image.content.annotations.count == 3)
    #expect(board.selectAnnotation(at: hidden, zoom: 1))
  }

  @Test("A caption beside the image keeps its distance to the edge that the crop moved")
  func caption() async throws {
    try await addFree([(200, 200)])
    let before = frame(0)
    #expect(board.tools.chooseTool(withKey: "r"))
    board.press(at: CGPoint(x: before.minX + 110, y: before.maxY + 20), zoom: 1)
    board.drag(to: CGPoint(x: before.minX + 150, y: before.maxY + 40), zoom: 1)
    board.release()
    func isCaption(at x: CGFloat, below: CGFloat) -> Bool {
      board.stepBack()
      return board.selectAnnotation(
        at: CGPoint(x: before.minX + x, y: before.minY + below), zoom: 1)
    }
    #expect(isCaption(at: 110, below: 230))

    try crop(to: CGRect(x: 20, y: 20, width: 160, height: 80))
    #expect(isCaption(at: 110, below: 130))
    #expect(!isCaption(at: 110, below: 230))

    try start().resetCrop()
    board.applyCrop()
    #expect(isCaption(at: 110, below: 230))

    // Beside what is left, it would lie on the next image of a row.
    try crop(to: CGRect(x: 20, y: 20, width: 60, height: 160))
    #expect(isCaption(at: 40, below: 210))
    #expect(!isCaption(at: 110, below: 210))
  }
}
