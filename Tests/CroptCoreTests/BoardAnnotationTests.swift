import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Annotating an image on the Board")
struct BoardAnnotationTests {
  private let story = BoardStory()
  private var board: Board { story.board }
  private var tools: BoardTools { board.tools }

  /// Images side by side, placed freely, without space for snapping to matter.
  private func addFree(_ sizes: [(Int, Int)] = [(200, 200), (200, 200)]) async throws {
    board.choose(.row)
    board.choose(.free)
    try await story.add(sizes)
  }

  private var yellow: AnnotationColor {
    AnnotationColor.palette.first { $0.name == "Yellow" }?.color ?? tools.style.color
  }

  private func choose(_ key: String) { #expect(tools.chooseTool(withKey: key)) }

  private func drag(_ start: CGPoint, _ end: CGPoint, with modifiers: DragModifiers = []) {
    board.press(at: start, zoom: 1)
    board.drag(to: end, zoom: 1, snaps: false, with: modifiers)
    board.release()
  }

  private func frame(_ image: Int) -> CGRect { board.scene.pictures[image].frame }

  /// The Annotations of each image, from the bottom one on.
  private var counts: [Int] { board.scene.pictures.map(\.image.content.annotations.count) }

  /// Draws a rectangle on an image, from 40 to 100 points in both directions.
  private func drawRectangle(on image: Int = 0) {
    choose("r")
    let origin = frame(image).origin
    drag(
      CGPoint(x: origin.x + 40, y: origin.y + 40), CGPoint(x: origin.x + 100, y: origin.y + 100))
  }

  /// What the selected Annotation covers, from the corner of an image, in points.
  private func place(on image: Int = 0) throws -> CGRect {
    let picture = board.scene.pictures[image]
    let one = try #require(picture.image.content.annotations.last)
    let scale = picture.frame.width / picture.image.content.crop.width
    let all = one.handles.map(\.position).reduce(CGRect.null) {
      $0.union(CGRect(origin: $1, size: .zero))
    }
    return CGRect(
      x: all.minX * scale, y: all.minY * scale, width: all.width * scale,
      height: all.height * scale)
  }

  @Test("The Board has the tools of the Editor, without those that come later")
  func toolList() {
    #expect(
      BoardTools.all.map(\.title) == [
        "Select", "Rectangle", "Ellipse", "Line", "Arrow", "Text", "Counter", "Pencil",
        "Highlighter",
      ])
    #expect(tools.tool == .select)
    #expect(!tools.chooseTool(withKey: "c"))
  }

  @Test(
    "Every tool draws on the image where the drag started",
    arguments: ["r", "e", "l", "a", "p", "h"])
  func draws(key: String) async throws {
    try await addFree()
    choose(key)
    drag(
      CGPoint(x: frame(0).midX, y: frame(0).midY),
      CGPoint(x: frame(1).midX, y: frame(1).midY + 20))
    #expect(counts == [1, 0])
    board.undo()
    #expect(counts == [0, 0])
    board.redo()
    #expect(counts == [1, 0])
  }

  @Test("A drag from the empty space draws nothing and chooses nothing")
  func emptySpace() async throws {
    try await addFree()
    choose("a")
    drag(CGPoint(x: frame(0).minX - 30, y: 20), CGPoint(x: frame(0).midX, y: frame(0).midY))
    #expect(counts == [0, 0])
    #expect(board.selection.isEmpty)
    #expect(tools.tool.title == "Arrow")
  }

  @Test("An Annotation moves and grows with its image, and undo takes both back in turn")
  func followsImage() async throws {
    try await addFree([(200, 200)])
    drawRectangle()
    #expect(try place() == CGRect(x: 40, y: 40, width: 60, height: 60))
    board.stepBack()
    board.stepBack()
    let old = frame(0)
    drag(CGPoint(x: old.maxX - 20, y: old.maxY - 20), CGPoint(x: old.maxX + 80, y: old.maxY - 20))
    #expect(frame(0).minX == old.minX + 100)
    #expect(try place() == CGRect(x: 40, y: 40, width: 60, height: 60))

    drag(
      CGPoint(x: frame(0).maxX, y: frame(0).maxY),
      CGPoint(x: frame(0).maxX + 200, y: frame(0).maxY + 200))
    #expect(frame(0).width == 400)
    #expect(try place() == CGRect(x: 80, y: 80, width: 120, height: 120))
    for _ in 0..<2 { board.undo() }
    #expect(frame(0) == old)
    #expect(counts == [1])
    board.undo()
    #expect(counts == [0])
  }

  @Test("The Export has the Annotation, at the size of the image")
  func export() async throws {
    try await addFree([(200, 200)])
    let before = try await story.cropt.copyBoard()
    drawRectangle()
    let after = try await story.cropt.copyBoard()
    let margin = Int(BoardStory.margin)
    let (old, new) = (try KnownImage.rows(of: before), try KnownImage.rows(of: after))
    #expect(old.count == new.count)
    #expect(old[margin + 70][margin + 40].red == 0)
    #expect(new[margin + 70][margin + 40].red > 200)
    #expect(new[margin + 70][margin + 70] == old[margin + 70][margin + 70])
  }

  @Test("A copy of an image has Annotations of its own, and deleting an image deletes its")
  func copiesAndDeletes() async throws {
    try await addFree([(200, 200)])
    drawRectangle()
    board.select(board.scene.pictures[0].id)
    #expect(tools.selectedAnnotation == nil)
    #expect(tools.tool == .select)
    board.duplicateSelection()
    #expect(counts == [1, 1])
    let ids = board.scene.pictures.flatMap { $0.image.content.annotations.map(\.id) }
    #expect(Set(ids).count == 2)
    board.deleteSelection()
    #expect(counts == [1])
    board.clear()
    #expect(counts.isEmpty)
    board.undo()
    #expect(counts == [1])
  }

  @Test("Where images overlap, the upper one gets the Annotation and covers those below")
  func overlap() async throws {
    try await addFree()
    drawRectangle(on: 0)
    board.stepBack()
    let upper = board.scene.pictures[1]
    let distance = frame(0).minX - upper.frame.minX
    drag(
      CGPoint(x: upper.frame.midX, y: upper.frame.midY),
      CGPoint(x: upper.frame.midX + distance, y: upper.frame.midY))
    #expect(frame(1) == frame(0))
    #expect(counts == [1, 0])
    let edge = CGPoint(x: frame(0).minX + 40, y: frame(0).minY + 70)
    #expect(board.annotationPart(at: edge, zoom: 1) == nil)
    drawRectangle()
    #expect(counts == [1, 1])

    board.stepBack()
    board.select(upper.id)
    board.sendSelectionToBack()
    #expect(board.scene.pictures[0].id == upper.id)
    #expect(counts == [1, 1])
  }

  @Test("An Annotation that the user drags to another image belongs to that one")
  func changesOwner() async throws {
    try await addFree()
    drawRectangle()
    board.stepBack()
    let start = CGPoint(x: frame(0).minX + 40, y: frame(0).minY + 55)
    drag(start, CGPoint(x: start.x + frame(1).minX - frame(0).minX, y: start.y))
    #expect(counts == [0, 1])
    #expect(try place(on: 1) == CGRect(x: 40, y: 40, width: 60, height: 60))
    board.undo()
    #expect(counts == [1, 0])
  }

  @Test("Another colour keeps the owner, also when another image lies there by now")
  func restyleKeepsOwner() async throws {
    try await addFree()
    drawRectangle()
    let id = try #require(tools.selectedAnnotation?.id)
    board.select(board.scene.pictures[1].id)
    board.nudgeSelection(by: CGVector(dx: frame(0).minX - frame(1).minX, dy: 0), at: 0)
    board.undo()
    board.redo()
    tools.restyle { $0.color = yellow }
    #expect(counts == [1, 0])
    #expect(board.scene.pictures[0].image.content.annotations[0].id == id)
  }

  @Test("The keys move, copy, stack and delete the chosen Annotation, each as one step")
  func keys() async throws {
    try await addFree([(200, 200)])
    drawRectangle()
    board.nudgeSelection(by: CGVector(dx: 1, dy: 0), at: 0)
    board.nudgeSelection(by: CGVector(dx: 1, dy: 0), at: 0.5)
    #expect(try place().minX == 42)
    board.undo()
    #expect(try place().minX == 40)
    board.duplicateSelection()
    #expect(counts == [2])
    #expect(try place().minX == 52)
    #expect(board.summary.isSelectionInFront)
    board.sendSelectionToBack()
    #expect(board.summary.isSelectionAtBack)
    #expect(try place().minX == 40)
    board.deleteSelection()
    #expect(counts == [1])
    #expect(!board.summary.hasSelection)
  }

  @Test("A text is typed on its image, as one step to undo")
  func typing() async throws {
    try await addFree()
    choose("t")
    let point = CGPoint(x: frame(1).minX + 30, y: frame(1).minY + 30)
    drag(point, point)
    #expect(tools.isTyping)
    tools.write("H")
    tools.write("Hi")
    #expect(counts == [0, 1])
    // It waits, because it would end the typing.
    try await story.cropt.addToBoard([ImageFile(try KnownImage.make(width: 40, height: 40))])
    #expect(counts == [0, 1])
    board.stepBack()
    #expect(!tools.isTyping)
    #expect(counts == [0, 1, 0])
    board.undo()
    board.undo()
    #expect(counts == [0, 0])
  }

  @Test("New Annotations have the size that fits the whole Board, and the style chosen last")
  func sizes() async throws {
    try await addFree([(200, 200)])
    choose("r")
    let small = tools.style.thickness
    tools.restyle { $0.color = yellow }
    try await addFree([(3000, 3000)])
    #expect(tools.style.thickness > 2 * small)
    #expect(tools.style.color == yellow)
  }

  @Test("The selected Annotation has the measures it is drawn with, and its place on the Board")
  func selectedMeasures() async throws {
    try await addFree([(200, 200), (400, 400)])
    drawRectangle(on: 1)
    let picture = board.scene.pictures[1]
    let drawn = try #require(picture.image.content.annotations.first)
    let selected = try #require(board.selectedAnnotation)
    #expect(selected.annotation.bounds == drawn.bounds)
    let onBoard = drawn.bounds.applying(selected.toBoard)
    #expect(abs(onBoard.minX - picture.frame(of: drawn.bounds).minX) < 0.01)
    #expect(abs(onBoard.maxY - picture.frame(of: drawn.bounds).maxY) < 0.01)
  }

  @Test("An Annotation can be selected by its ID, and has a name to be read aloud")
  func selectWithoutPointer() async throws {
    try await addFree()
    choose("t")
    let point = CGPoint(x: frame(0).minX + 30, y: frame(0).minY + 30)
    drag(point, point)
    #expect(board.typingField != nil)
    tools.write("Hi")
    #expect(board.typingField?.text == "Hi")
    board.stepBack()
    #expect(board.typingField == nil)
    let text = try #require(board.scene.pictures[0].image.content.annotations.first)
    #expect(text.spokenName == "Text “Hi”")
    board.select(board.scene.pictures[1].id)
    #expect(tools.selectedAnnotation == nil)
    board.selectAnnotation(text.id)
    #expect(tools.selectedAnnotation?.id == text.id)
    #expect(board.selection.isEmpty)
  }

  @Test("An Annotation is drawn again when it looks different, and a Highlighter also with others")
  func samePicture() async throws {
    try await addFree()
    drawRectangle()
    choose("h")
    let origin = frame(0).origin
    drag(
      CGPoint(x: origin.x + 20, y: origin.y + 70), CGPoint(x: origin.x + 120, y: origin.y + 70))
    let before = board.scene.pictures[0].image
    let ids = before.content.annotations.map(\.id)
    choose("v")
    board.selectAnnotation(ids[1])
    tools.restyle { $0.color = yellow }
    let marked = board.scene.pictures[0].image
    #expect(marked.hasSamePicture(of: ids[0], as: before))
    board.selectAnnotation(ids[0])
    tools.restyle { $0.color = yellow }
    let after = board.scene.pictures[0].image
    #expect(!after.hasSamePicture(of: ids[0], as: marked))
    #expect(!after.hasSamePicture(of: ids[1], as: marked))
  }
}
