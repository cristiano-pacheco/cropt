import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("Resizing images on the Board, and snapping to neighbours")
struct BoardResizingTests {
  private let story = BoardStory()
  private var board: Board { story.board }

  /// Images of these sizes in a row, 24 points apart, placed freely.
  private func addFree(_ sizes: [(Int, Int)]) async throws {
    board.choose(.row)
    board.choose(.free)
    try await story.add(sizes)
  }

  /// Selects an image and drags a corner of it.
  private func resize(
    _ image: Int, _ corner: BoxHandle, by distance: CGVector, zoom: CGFloat = 1,
    snaps: Bool = true
  ) async throws {
    try await story.click(image)
    let place = try #require(try await story.places()[image])
    let start = story.onBoard(corner.position(on: place))
    drag(from: start, by: distance, zoom: zoom, snaps: snaps)
  }

  private func drag(from start: CGPoint, by distance: CGVector, zoom: CGFloat, snaps: Bool) {
    board.press(at: start, zoom: zoom)
    for part in [0.5, 1] {
      board.drag(
        to: CGPoint(x: start.x + distance.dx * part, y: start.y + distance.dy * part), zoom: zoom,
        snaps: snaps)
    }
    board.release()
  }

  // MARK: Resizing

  @Test("Every corner resizes in proportion, and the opposite one stays")
  func corners() async throws {
    try await addFree([(100, 80), (100, 80)])
    for (corner, distance, wanted) in [
      (
        BoxHandle.bottomRight, CGVector(dx: 50, dy: 40),
        CGRect(x: 124, y: 0, width: 150, height: 120)
      ),
      // The page grows to the top, so image 0 is lower in the Export.
      (.topRight, CGVector(dx: 50, dy: -40), CGRect(x: 124, y: 0, width: 150, height: 120)),
      // Much wider than high: the pointer is put on the diagonal.
      (.bottomRight, CGVector(dx: 82, dy: 0), CGRect(x: 124, y: 0, width: 150, height: 120)),
    ] {
      try await resize(1, corner, by: distance)
      #expect(try await story.places()[1] == wanted)
      board.undo()
    }
    // Image 0 grows to the left and to the top, and its other corner stays 24 points from image 1.
    for corner in [BoxHandle.topLeft, .bottomLeft] {
      try await resize(0, corner, by: CGVector(dx: -50, dy: corner == .topLeft ? -40 : 40))
      let places = try await story.places()
      #expect(places[0] == CGRect(x: 0, y: 0, width: 150, height: 120))
      #expect(places[1]?.origin == CGPoint(x: 174, y: corner == .topLeft ? 40 : 0))
      board.undo()
    }
  }

  @Test("An image never becomes too small to take hold of")
  func smallest() async throws {
    try await addFree([(100, 80), (16, 12)])
    try await resize(0, .bottomRight, by: CGVector(dx: -400, dy: -300))
    #expect(try await story.places()[0]?.size == CGSize(width: 30, height: 24))
    // One that was smaller from the start does not leap.
    try await resize(1, .bottomRight, by: CGVector(dx: -5, dy: -5))
    #expect(try await story.places()[1]?.size == CGSize(width: 16, height: 12))
  }

  @Test("Small and large again gives the same Export, and one resize is one step to undo")
  func quality() async throws {
    try await addFree([(400, 300)])
    let before = try await KnownImage.rows(of: story.cropt.copyBoard())
    try await resize(0, .bottomRight, by: CGVector(dx: -320, dy: -240))
    #expect(try await story.places()[0]?.size == CGSize(width: 80, height: 60))
    try await resize(0, .bottomRight, by: CGVector(dx: 318, dy: 241))
    #expect(try await KnownImage.rows(of: story.cropt.copyBoard()) == before)

    board.undo()
    #expect(try await story.places()[0]?.size == CGSize(width: 80, height: 60))
    board.undo()
    #expect(try await KnownImage.rows(of: story.cropt.copyBoard()) == before)
  }

  @Test("In rows a resized image keeps its size, the others make room, and a new layout undoes it")
  func tidy() async throws {
    board.choose(.row)
    try await story.add([(100, 80), (100, 80), (100, 80)])
    try await resize(0, .bottomRight, by: CGVector(dx: 50, dy: 40))
    var places = try await story.places()
    #expect(places[0] == CGRect(x: 0, y: 0, width: 150, height: 120))
    #expect(places[1] == CGRect(x: 174, y: 0, width: 100, height: 80))
    // The rows hold the other corners.
    #expect(board.corners == [.bottomRight])

    try await story.add([(100, 80)])
    #expect(try await story.places()[0]?.width == 150)
    board.choose(.column)
    places = try await story.places()
    #expect(places.values.allSatisfy { $0.width == 100 })
  }

  @Test("Keys resize the selected image, and several in a row are one step to undo")
  func keyboard() async throws {
    try await addFree([(100, 80), (100, 80)])
    board.resizeSelection(by: 10, at: 1)
    #expect(try await story.places()[1]?.width == 100)
    try await story.click(1)
    for time in [2, 2.5, 3] { board.resizeSelection(by: 25, at: time) }
    #expect(try await story.places()[1] == CGRect(x: 124, y: 0, width: 175, height: 140))
    board.undo()
    #expect(try await story.places()[1] == CGRect(x: 124, y: 0, width: 100, height: 80))
  }

  // MARK: Snapping

  @Test(
    "A moved image snaps to the edges, centres and spaces of others",
    arguments: [
      // Its top to the top of the others.
      (CGVector(dx: 40, dy: 4), CGPoint(x: 540, y: 0)),
      // Its left edge to the left edge of image 1, and its top to the bottom of it.
      (CGVector(dx: -376 + 5, dy: 80 - 5), CGPoint(x: 124, y: 80)),
      // Its centre to the centre of image 1.
      (CGVector(dx: -376 + 25 - 4, dy: 150), CGPoint(x: 149, y: 150)),
      // As far from image 1 as that is from image 0.
      (CGVector(dx: -252 + 5, dy: 20), CGPoint(x: 248, y: 20)),
      // Too far from everything.
      (CGVector(dx: 40, dy: 7), CGPoint(x: 540, y: 7)),
    ])
  func moving(distance: CGVector, wanted: CGPoint) async throws {
    try await addFree([(100, 80), (100, 80), (50, 40)])
    // Away from the row first, to 500 points from the left.
    try await story.drag(2, by: CGVector(dx: 252, dy: 0))
    #expect(try await story.places()[2]?.origin == CGPoint(x: 500, y: 0))
    try await story.drag(2, by: distance)
    #expect(try await story.places()[2]?.origin == wanted)
  }

  @Test("A guide shows what the image snapped to, until the user lets go")
  func guide() async throws {
    try await addFree([(100, 80), (100, 80)])
    let start = try await story.middle(of: 1)
    board.press(at: start, zoom: 1)
    let caught = board.drag(to: CGPoint(x: start.x + 200, y: start.y + 5), zoom: 1)
    #expect(caught)
    #expect(board.snap.edges.map(\.from.y).sorted() == [0, 40, 80])
    #expect(board.snap.edges.allSatisfy { $0.from.x == 0 && $0.to.x == 424 })
    // Still held by the same thing, so there is no second tap.
    let caughtAgain = board.drag(to: CGPoint(x: start.x + 200, y: start.y + 3), zoom: 1)
    #expect(!caughtAgain)
    board.release()
    #expect(board.snap.edges.isEmpty)
  }

  @Test("⌘ turns snapping off, and at every zoom it reaches as far on screen")
  func reach() async throws {
    try await addFree([(100, 80), (100, 80)])
    let start = try await story.middle(of: 1)
    for (zoom, snaps, distance, wanted) in [
      (1, false, 4, 4), (2, true, 4, 4), (2, true, 2.5, 0), (0.5, true, 11, 0), (0.5, true, 13, 13),
    ] as [(CGFloat, Bool, CGFloat, CGFloat)] {
      drag(from: start, by: CGVector(dx: 200, dy: distance), zoom: zoom, snaps: snaps)
      #expect(try await story.places()[1]?.minY == wanted)
      board.undo()
    }
  }

  @Test("A resized image snaps to the width and the height of others, and to its own size")
  func resizing() async throws {
    try await addFree([(160, 60), (100, 100), (200, 50)])
    try await story.drag(1, by: CGVector(dx: 0, dy: 300))
    for (distance, wanted) in [(55, 160), (105, 200), (-37, 60), (33, 133), (3, 100)] {
      try await resize(1, .bottomRight, by: CGVector(dx: distance, dy: distance))
      #expect(try await story.places()[1]?.width == CGFloat(wanted))
      board.undo()
    }
    try await resize(1, .bottomRight, by: CGVector(dx: 55, dy: 55), snaps: false)
    #expect(try await story.places()[1]?.width == 155)
  }
}
