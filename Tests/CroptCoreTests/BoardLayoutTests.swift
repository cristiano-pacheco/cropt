import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("The layouts of the Board")
struct BoardLayoutTests {
  private let story = BoardStory()

  /// Four images of 100 × 80 points.
  private static let same = [(Int, Int)](repeating: (100, 80), count: 4)

  // MARK: Tidy

  @Test("The Board starts as a grid, where up to three images lie side by side")
  func start() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80)])
    #expect(story.board.summary.layout == .grid)
    #expect(try await story.rows() == [[0, 1, 2]])

    try await story.add([(100, 80)])
    #expect(try await story.rows() == [[0, 1, 2], [3]], "The next one starts a row")
  }

  @Test(
    "Each layout puts the images in their order, with the same space between them",
    arguments: [
      (BoardLayout.row, [[0, 1, 2, 3, 4]]), (.column, [[0], [1], [2], [3], [4]]),
      (.twoRows, [[0, 1, 2], [3, 4]]), (.grid, [[0, 1, 2], [3, 4]]),
    ])
  func layouts(_ layout: BoardLayout, rows: [[Int]]) async throws {
    try await story.add(Self.same + [(100, 80)])

    story.board.choose(layout)

    #expect(story.board.summary.layout == layout)
    #expect(try await story.rows() == rows)
    for (row, images) in rows.enumerated() {
      for (column, image) in images.enumerated() {
        #expect(
          try await story.places()[image]
            == CGRect(x: column * 124, y: row * 104, width: 100, height: 80))
      }
    }
  }

  @Test("Images in a row get the same height, and rows of about the same width the same width")
  func alignment() async throws {
    try await story.add([(200, 100), (60, 120), (150, 150), (210, 105)])
    #expect(try await story.rows() == [[0, 1], [2, 3]])

    let places = try await story.places()
    let (one, two, three, four) = try (
      #require(places[0]), #require(places[1]), #require(places[2]), #require(places[3])
    )
    #expect(abs(one.height - two.height) <= 1 && abs(three.height - four.height) <= 1)
    #expect(abs(two.maxX - four.maxX) <= 1, "Both rows end at the same place")
    #expect(abs(two.minX - one.maxX - 24) <= 1 && abs(four.minX - three.maxX - 24) <= 1)
    #expect(abs(three.minY - one.maxY - 24) <= 1)
    #expect(abs(one.width / one.height - 2) < 0.05, "No image is stretched")
    #expect(one.width <= 200 && four.width <= 210, "or enlarged")
  }

  @Test("A tiny image keeps its size, and does not make the others tiny")
  func tinyImage() async throws {
    try await story.add([(200, 160), (30, 20), (210, 160)])
    let places = try await story.places()
    #expect(places[0]?.size == CGSize(width: 200, height: 160))
    #expect(places[1]?.size == CGSize(width: 30, height: 20))
  }

  @Test("New images arrive in the layout that was chosen last")
  func arriving() async throws {
    try await story.add([(100, 80)])
    story.board.choose(.column)
    try await story.add([(100, 80), (100, 80)])
    #expect(try await story.rows() == [[0], [1], [2]])
  }

  @Test("No layout ever changes the pixels: a smaller image gets all of them back")
  func pixels() async throws {
    try await story.add([(100, 80), (150, 120)])
    #expect(try await story.places()[1]?.size == CGSize(width: 100, height: 80))
    story.board.choose(.column)
    #expect(try await story.places()[1]?.size == CGSize(width: 150, height: 120))
  }

  // MARK: Free

  @Test("Free leaves everything where it is, and new images arrive at the size they had on screen")
  func free() async throws {
    try await story.add([(100, 80), (150, 120)])
    let before = try await story.places()

    story.board.choose(.free)
    #expect(story.board.summary.layout == .free)
    #expect(try await story.places() == before)

    try await story.add([(120, 160)])
    let after = try await story.places()
    #expect(after[0] == before[0] && after[1] == before[1])
    #expect(after[2] == CGRect(x: 0, y: 80 + 24, width: 120, height: 160))
  }

  @Test("After Free, a tidy layout takes the images the way a person reads them")
  func readingOrder() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80)])
    story.board.choose(.free)
    // The first image goes below the others, and is also put in front.
    try await story.drag(0, by: CGVector(dx: 30, dy: 200))
    story.board.bringSelectionToFront()

    story.board.choose(.row)
    #expect(try await story.rows() == [[1, 2, 0]])
  }

  // MARK: Undo

  @Test("A layout is one step to undo, and brings the choice back too")
  func undo() async throws {
    try await story.add(Self.same)
    let grid = try await story.places()
    story.board.choose(.column)
    let column = try await story.places()

    story.board.undo()
    #expect(try await story.places() == grid)
    #expect(story.board.summary.layout == .grid)
    story.board.redo()
    #expect(try await story.places() == column)
    #expect(story.board.summary.layout == .column)
  }

  @Test("Choosing the same layout again leaves no step to undo")
  func sameLayout() async throws {
    try await story.add(Self.same)
    story.board.choose(.grid)
    story.board.undo()
    #expect(story.board.summary.isEmpty, "The only step was adding the images")
  }

  @Test("A layout chosen on an empty Board counts for the first images, and is no step to undo")
  func emptyBoard() async throws {
    story.board.choose(.column)
    #expect(!story.board.canUndo)
    try await story.add([(100, 80), (100, 80)])
    #expect(try await story.rows() == [[0], [1]])
  }

  @Test("Images keep their size while the user drags, and line up again after it")
  func sizesDuringDrag() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80), (150, 120)])
    #expect(try await story.places()[3]?.height == 80)
    let start = try await story.middle(of: 3)
    story.board.press(at: start, zoom: 1)
    // To a row of its own, below the others.
    story.move(from: start, to: CGPoint(x: start.x, y: start.y + 100))
    #expect(try await story.places()[3]?.height == 80)
    story.board.release()
    #expect(try await story.rows() == [[0, 1], [2], [3]])
    #expect(try await story.places()[3]?.height == 120)
  }
}
