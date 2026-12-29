import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("Selecting, moving and stacking images on the Board")
struct BoardMovingTests {
  private let story = BoardStory()
  private var board: Board { story.board }

  /// Images of 100 × 80 points in a row, placed freely.
  private func addFree(_ count: Int = 3) async throws {
    board.choose(.row)
    try await story.add([(Int, Int)](repeating: (100, 80), count: count))
    board.choose(.free)
  }

  /// Deletes what is selected and says which images that were.
  private func selected() async throws -> Set<Int> {
    let all = try await Set(story.places().keys)
    guard board.summary.hasSelection else { return [] }
    board.deleteSelection()
    defer { board.undo() }
    guard !board.summary.isEmpty else { return all }
    return try await all.subtracting(story.places().keys)
  }

  // MARK: Selecting

  @Test("A click selects the topmost image there, and a click beside all images none")
  func click() async throws {
    try await addFree()
    try await story.click(1)
    #expect(try await selected() == [1])

    // Image 0 goes over image 1, but below it in the stack.
    try await story.drag(0, by: CGVector(dx: 80, dy: 0))
    board.press(at: story.onBoard(CGPoint(x: 80, y: 40)), zoom: 1)
    board.release()
    #expect(try await selected() == [1])

    board.press(at: CGPoint(x: -20, y: -20), zoom: 1)
    board.release()
    #expect(!board.summary.hasSelection)
  }

  @Test("⇧ adds an image to the selection, and takes it away again")
  func extending() async throws {
    try await addFree()
    try await story.click(0)
    try await story.click(2, extending: true)
    #expect(try await selected() == [0, 2])

    try await story.click(0)
    try await story.click(2, extending: true)
    try await story.click(0, extending: true)
    #expect(try await selected() == [2])
  }

  @Test("Dragging over the empty surface selects every image the area touches")
  func marquee() async throws {
    try await addFree()
    story.drag(from: CGPoint(x: -30, y: -30), to: CGPoint(x: 130, y: 10))
    #expect(try await selected() == [0, 1])

    try await story.click(2)
    story.drag(from: CGPoint(x: -30, y: -30), to: CGPoint(x: 10, y: 10), extending: true)
    #expect(try await selected() == [0, 2])
  }

  @Test("Without a pointer, each image can be reached in reading order")
  func keyboardSelection() async throws {
    try await addFree()
    for wanted in [0, 1, 2, 2] {
      board.selectNext(forward: true)
      #expect(try await selected() == [wanted])
      // Deleting and bringing back forgets the selection.
      try await story.click(wanted)
    }
    board.selectNext(forward: false)
    #expect(try await selected() == [1])
    board.selectAll()
    #expect(try await selected() == [0, 1, 2])
  }

  // MARK: Moving in Free

  @Test("In Free an image goes where the user drags it, and the Export ends around everything")
  func dragFree() async throws {
    try await addFree()
    try await story.drag(0, by: CGVector(dx: -50, dy: 130))

    let places = try await story.places()
    #expect(places[0] == CGRect(x: 0, y: 130, width: 100, height: 80))
    #expect(places[1] == CGRect(x: 174, y: 0, width: 100, height: 80))
    let copy = try await story.cropt.copyBoard()
    #expect(copy.width == 48 + 50 + 348 + 48 && copy.height == 48 + 210 + 48)
  }

  @Test("Several selected images move together, and one drag is one step to undo")
  func dragTogether() async throws {
    try await addFree()
    let before = try await story.places()
    try await story.click(0)
    try await story.click(1, extending: true)
    try await story.drag(1, by: CGVector(dx: 10, dy: 120))

    let after = try await story.places()
    #expect(after[0]?.minY == 120 && after[1]?.minY == 120 && after[2]?.minY == 0)
    #expect(after[1].map(\.minX) == after[0].map { $0.minX + 124 })

    board.undo()
    #expect(try await story.places() == before)
    board.redo()
    #expect(try await story.places() == after)
  }

  @Test("A hand that shakes during a click moves nothing")
  func shaking() async throws {
    try await addFree()
    let before = try await story.places()
    try await story.drag(0, by: CGVector(dx: 1, dy: 2))
    #expect(try await story.places() == before)
    #expect(try await selected() == [0])
    board.undo()  // Free
    board.undo()  // The images
    #expect(board.summary.isEmpty)
  }

  @Test("Undo and Escape during a drag take back only the drag")
  func cancel() async throws {
    try await addFree()
    let before = try await story.places()
    let start = try await story.middle(of: 0)
    for cancel in [{ board.undo() }, { board.stepBack() }] {
      board.press(at: start, zoom: 1)
      story.move(from: start, to: CGPoint(x: 300, y: 300))
      cancel()
      board.release()
      #expect(try await story.places() == before)
      #expect(board.summary.layout == .free)
    }
  }

  @Test("Images that arrive during a drag come in after it")
  func arriving() async throws {
    try await addFree(1)
    let start = try await story.middle(of: 0)
    board.press(at: start, zoom: 1)
    story.move(from: start, to: CGPoint(x: start.x + 40, y: start.y))
    try await story.add([(100, 80)])
    #expect(try await story.places().count == 1)
    board.release()
    #expect(try await story.places().count == 2)
    board.undo()
    #expect(try await story.places().count == 1)
  }

  // MARK: Moving in a tidy layout

  @Test("A dragged image lands where the pointer is, and the others make room")
  func reorder() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80)])
    try await story.drag(0, by: CGVector(dx: 200, dy: 0))
    #expect(try await story.rows() == [[1, 0, 2]])
    try await story.drag(0, by: CGVector(dx: 160, dy: 5))
    #expect(try await story.rows() == [[1, 2, 0]])
    board.undo()
    #expect(try await story.rows() == [[1, 0, 2]])
  }

  @Test("Below all rows a dragged image starts a row of its own, and the picker says so")
  func newRow() async throws {
    board.choose(.row)
    try await story.add([(100, 80), (100, 80), (100, 80)])
    board.choose(.row)
    try await story.drag(1, by: CGVector(dx: 0, dy: 160))
    #expect(try await story.rows() == [[0, 2], [1]])
    #expect(board.summary.layout == .twoRows)
  }

  @Test("While the user drags, the others already show the new order")
  func makingRoom() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80)])
    let start = try await story.middle(of: 0)
    board.press(at: start, zoom: 1)
    story.move(from: start, to: CGPoint(x: start.x + 250, y: start.y))
    #expect(board.lifted.count == 1)
    #expect(board.lifted.values.first?.minX == 250, "It follows the pointer")
    #expect(try await story.rows() == [[1, 2, 0]], "The place where it will land")

    board.stepBack()
    #expect(try await story.rows() == [[0, 1, 2]])
  }

  @Test("Two selected images move together in a tidy layout too")
  func reorderTogether() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80)])
    try await story.click(0)
    try await story.click(1, extending: true)
    try await story.drag(1, by: CGVector(dx: 150, dy: 0))
    #expect(try await story.rows() == [[2, 0, 1]])
  }

  // MARK: Arrow keys

  @Test("Arrow keys move by small steps in Free, and quick repeats are one step to undo")
  func nudging() async throws {
    try await addFree()
    let before = try await story.places()
    try await story.click(0)
    for time in [1.0, 1.3, 1.6] { board.nudgeSelection(by: CGVector(dx: 0, dy: 10), at: time) }
    #expect(try await story.places()[0]?.minY == 30)
    board.nudgeSelection(by: CGVector(dx: 0, dy: 1), at: 9)
    #expect(try await story.places()[0]?.minY == 31)

    board.undo()
    #expect(try await story.places()[0]?.minY == 30)
    board.undo()
    #expect(try await story.places() == before)
  }

  @Test("In a tidy layout an arrow key goes one place on, and a column stays a column")
  func stepping() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80), (100, 80)])
    try await story.click(0)
    board.nudgeSelection(by: CGVector(dx: 1, dy: 0), at: 1)
    #expect(try await story.rows() == [[1, 0], [2, 3]])
    board.nudgeSelection(by: CGVector(dx: 1, dy: 0), at: 9)
    #expect(try await story.rows() == [[1], [0, 2, 3]])

    board.choose(.column)
    board.nudgeSelection(by: CGVector(dx: 0, dy: 1), at: 20)
    #expect(try await story.rows() == [[1], [2], [0], [3]])
    #expect(board.summary.layout == .column)
  }

  // MARK: Stacking, copies and deleting

  @Test("The user chooses which image lies in front, and that can be undone")
  func stacking() async throws {
    try await addFree(2)
    try await story.drag(0, by: CGVector(dx: 104, dy: 0))
    #expect(board.summary.canStack && board.summary.isSelectionAtBack)
    #expect(try await story.places()[0]?.width != 100, "Image 1 covers a part")

    board.bringSelectionToFront()
    #expect(try await story.places()[0]?.width == 100)
    #expect(board.summary.isSelectionInFront)
    board.sendSelectionToBack()
    #expect(try await story.places()[1]?.width == 100)
    board.undo()
    #expect(try await story.places()[0]?.width == 100)
  }

  @Test("In a tidy layout nothing overlaps, so there is no order to change")
  func noStacking() async throws {
    try await story.add([(100, 80), (100, 80)])
    try await story.click(0)
    #expect(!board.summary.canStack)
    board.bringSelectionToFront()
    board.undo()
    #expect(board.summary.isEmpty, "It left no step")
  }

  @Test("A copy comes right after its original, or beside it in Free, and is selected")
  func duplicating() async throws {
    try await story.add([(100, 80), (100, 80)])
    try await story.click(0)
    board.duplicateSelection()
    #expect(board.scene.pictures.count == 3)
    #expect(try await story.places()[0]?.width == 224, "The two lie side by side")
    board.deleteSelection()
    #expect(try await story.places()[0]?.width == 100)

    board.choose(.free)
    try await story.click(0)
    board.duplicateSelection()
    #expect(try await story.places()[0] == CGRect(x: 0, y: 0, width: 124, height: 104))
    board.undo()
    #expect(try await story.places()[0]?.width == 100)
  }

  @Test("Deleting closes the gap in a tidy layout, and undo brings the image back")
  func deleting() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80)])
    let before = try await story.places()
    try await story.click(1)
    board.deleteSelection()
    #expect(try await story.places().keys.sorted() == [0, 2])
    #expect(try await story.places()[2]?.minX == 124)
    #expect(!board.summary.hasSelection)
    board.undo()
    #expect(try await story.places() == before)
  }

  @Test("Undo takes back the images that came last, and redo brings them back")
  func undoAdding() async throws {
    try await story.add([(100, 80)])
    try await story.add([(100, 80), (100, 80)])
    board.undo()
    #expect(try await story.places().keys.sorted() == [0])
    board.undo()
    #expect(board.summary.isEmpty && !board.canUndo && board.canRedo)
    board.redo()
    board.redo()
    #expect(try await story.places().count == 3 && !board.canRedo)
  }
}
