import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("What an Annotation on the Board belongs to")
struct BoardOwnerTests {
  private let story = BoardStory()
  private var board: Board { story.board }
  private var tools: BoardTools { board.tools }

  /// Two images side by side, placed freely.
  private func addFree(_ sizes: [(Int, Int)] = [(200, 200), (200, 200)]) async throws {
    board.choose(.row)
    board.choose(.free)
    try await story.add(sizes)
  }

  private func frame(_ image: Int) -> CGRect { board.scene.pictures[image].frame }
  private var counts: [Int] { board.scene.pictures.map(\.image.content.annotations.count) }
  private var overlays: [BoardScene.Overlay] { board.scene.overlays }
  /// Where each Annotation above the images is seen.
  private var places: [CGRect] { overlays.map { board.scene.place($0).frame } }

  private func drag(_ key: String, _ start: CGPoint, _ end: CGPoint) {
    #expect(tools.chooseTool(withKey: key))
    board.press(at: start, zoom: 1)
    board.drag(to: end, zoom: 1, snaps: false)
    board.release()
  }

  private func write(_ text: String, at point: CGPoint) {
    drag("t", point, point)
    tools.write(text)
    board.stepBack()
  }

  /// Moves an image of the Board with the pointer, held at its lower left corner.
  private func move(_ image: Int, by distance: CGVector) {
    let start = CGPoint(x: frame(image).minX + 20, y: frame(image).maxY - 20)
    drag("v", start, CGPoint(x: start.x + distance.dx, y: start.y + distance.dy))
  }

  private func middle(_ image: Int) -> CGPoint {
    CGPoint(x: frame(image).midX, y: frame(image).midY)
  }

  @Test("A line between two images follows both", arguments: ["a", "l"])
  func link(key: String) async throws {
    try await addFree()
    drag(key, middle(0), middle(1))
    #expect(counts == [0, 0])
    func ends() throws -> [CGPoint] {
      board.selectAnnotation(try #require(overlays.first).id)
      let (line, toBoard) = try #require(board.selectedAnnotation)
      return line.handles.filter { $0.kind != .middle }.map { $0.position.applying(toBoard) }
    }
    #expect(try ends() == [middle(0), middle(1)])
    move(1, by: CGVector(dx: 100, dy: 150))
    #expect(try ends() == [middle(0), middle(1)])
    move(0, by: CGVector(dx: -30, dy: 40))
    #expect(try ends() == [middle(0), middle(1)])
    // It is seen in the hand too, although the scene has the image somewhere else.
    let seen = board.scene.place(
      overlays[0], seenAt: [board.scene.pictures[1].id: frame(1).offsetBy(dx: 500, dy: 0)])
    #expect(seen.frame.maxX > frame(1).maxX + 200)

    board.selectAll()
    board.duplicateSelection()
    #expect(overlays.count == 2)
    board.select(board.scene.pictures[0].id)
    board.duplicateSelection()
    #expect(overlays.count == 2)
    board.select(board.scene.pictures[0].id)
    board.deleteSelection()
    #expect(overlays.count == 1)
    board.undo()
    #expect(overlays.count == 2)
  }

  @Test("A line with one end on an image belongs to that one", arguments: [false, true])
  func oneEnd(fromImage: Bool) async throws {
    try await addFree()
    let away = CGPoint(x: middle(1).x, y: frame(1).maxY + 200)
    drag("a", fromImage ? middle(1) : away, fromImage ? away : middle(1))
    #expect(counts == [0, 1])
  }

  @Test("Another mark over both goes with the one it covers most", arguments: ["r", "e", "p", "h"])
  func overBoth(key: String) async throws {
    try await addFree()
    drag(
      key, CGPoint(x: frame(0).maxX - 30, y: frame(0).minY + 40),
      CGPoint(x: frame(1).minX + 90, y: frame(1).minY + 100))
    #expect(counts == [0, 0])
    let old = try #require(places.first)
    move(0, by: CGVector(dx: -40, dy: 10))
    #expect(places == [old])
    move(1, by: CGVector(dx: 50, dy: 60))
    #expect(abs(places[0].minX - old.minX - 50) < 0.01)
    #expect(abs(places[0].minY - old.minY - 60) < 0.01)
  }

  @Test("A caption near an image belongs to it, and one farther away to the Board")
  func captions() async throws {
    try await addFree()
    write("Near", at: CGPoint(x: frame(0).minX, y: frame(0).maxY + 40))
    #expect(counts == [1, 0])
    write("Far", at: CGPoint(x: frame(0).minX, y: frame(0).maxY + 200))
    #expect(counts == [1, 0])
    let title = try #require(places.first)
    let page = board.scene.page
    #expect(page.maxY == title.maxY + BoardStory.margin)

    move(0, by: CGVector(dx: 0, dy: -50))
    board.choose(.column)
    #expect(places == [title])
    #expect(counts == [1, 0])
    board.clear()
    #expect(overlays.isEmpty)
    #expect(board.scene.page.isEmpty)
    board.undo()
    #expect(places == [title])
  }

  @Test("A text gets its owner from all that was written, and another word does not change it")
  func growingText() async throws {
    try await addFree()
    let start = CGPoint(x: frame(0).maxX - 20, y: frame(0).midY)
    write("A long text over both", at: start)
    #expect(counts == [0, 0])
    #expect(overlays.count == 1)
    let id = overlays[0].id
    move(1, by: CGVector(dx: 600, dy: 0))
    board.selectAnnotation(id)
    #expect(tools.editSelectedText())
    tools.write("A long text over one of them")
    board.stepBack()
    #expect(overlays.map(\.id) == [id])
  }

  @Test("From its image to the empty space and back, nothing jumps")
  func leavesAndReturns() async throws {
    try await addFree([(200, 200), (400, 400)])
    let origin = frame(1).origin
    drag(
      "r", CGPoint(x: origin.x + 40, y: origin.y + 40),
      CGPoint(x: origin.x + 200, y: origin.y + 180))
    #expect(counts == [0, 1])
    let distance = CGVector(dx: 0, dy: frame(1).height + 100)
    // Between two handles.
    let edge = CGPoint(x: origin.x + 80, y: origin.y + 40)
    let away = CGPoint(x: edge.x, y: edge.y + distance.dy)
    drag("v", edge, away)
    #expect(counts == [0, 0])
    #expect(
      places == [CGRect(x: origin.x + 40, y: origin.y + 40 + distance.dy, width: 160, height: 140)])
    let id = try #require(overlays.first).id
    drag("v", away, edge)
    #expect(counts == [0, 1])
    let back = try #require(board.selectedAnnotation)
    #expect(back.annotation.id == id)
    let corner = try #require(back.annotation.handles.first).position.applying(back.toBoard)
    #expect(abs(corner.x - origin.x - 40) < 0.01 && abs(corner.y - origin.y - 40) < 0.01)
    board.undo()
    #expect(places.count == 1)
  }

  @Test("What is drawn later lies on earlier ones, also on a line between images")
  func laterOnes() async throws {
    try await addFree()
    drag("a", middle(0), middle(1))
    let place = CGPoint(x: middle(1).x - 40, y: middle(1).y)
    drag("n", place, place)
    #expect(overlays.map(\.spokenName) == ["Arrow", "Counter"])
    let counter = overlays[1].id
    #expect(board.selectAnnotation(at: place, zoom: 1))
    #expect(tools.selectedAnnotation?.id == counter)
    // It still belongs to its image.
    let old = places[1]
    move(1, by: CGVector(dx: 30, dy: 0))
    #expect(abs(places[1].minX - old.minX - 30) < 0.01)
    board.selectAnnotation(counter)
    board.sendSelectionToBack()
    #expect(overlays.map(\.spokenName) == ["Arrow"])
    #expect(counts == [0, 1])
  }

  @Test("Counters have one numbering, whatever they belong to")
  func counters() async throws {
    try await addFree()
    let far = CGPoint(x: frame(0).midX, y: frame(0).maxY + 300)
    for place in [middle(0), far, middle(1)] { drag("n", place, place) }
    #expect(counts == [1, 1])
    #expect(overlays.count == 1)
    let second = board.scene.pictures[1].image
    let id = try #require(second.content.annotations.first?.id)
    let three = try await story.cropt.copyBoard()

    board.selectAnnotation(overlays[0].id)
    board.deleteSelection()
    #expect(!board.scene.pictures[1].image.hasSamePicture(of: id, as: second))
    #expect(board.scene.pictures[1].image != second)
    let two = try await story.cropt.copyBoard()
    #expect(two.height < three.height)
    // Its digit changed. The first one did not.
    let (old, new) = (try KnownImage.rows(of: three), try KnownImage.rows(of: two))
    let margin = Int(BoardStory.margin)
    func differs(_ columns: Range<Int>) -> Bool {
      (margin..<margin + 200).contains { row in
        columns.contains { old[row][$0] != new[row][$0] }
      }
    }
    #expect(!differs(margin..<margin + 200))
    #expect(differs(two.width - margin - 200..<two.width - margin))
  }

  @Test("The Export has what lies between the images, at its place")
  func export() async throws {
    try await addFree()
    drag("r", CGPoint(x: middle(0).x, y: middle(0).y), CGPoint(x: middle(1).x, y: middle(1).y + 40))
    let place = places[0].offsetBy(
      dx: -board.scene.page.minX, dy: -board.scene.page.minY)
    let rows = try KnownImage.rows(of: await story.cropt.copyBoard())
    // On its upper edge, over the first image, the space between and the second image.
    for x in [place.minX + 20, place.midX, place.maxX - 20] {
      let pixel = rows[Int(place.minY)][Int(x)]
      #expect(pixel.red > 200 && pixel.green < 120)
    }
  }

  @Test("A Highlighter beside its image is mixed with what is beneath in both ways")
  func tint() async throws {
    try await addFree()
    let row = frame(0).midY
    drag(
      "h", CGPoint(x: frame(0).maxX - 60, y: row), CGPoint(x: frame(1).minX + 60, y: row))
    let placed = board.scene.place(try #require(overlays.first))
    #expect(placed.isTint)
    let pictures = try #require(placed.pictures(scale: 1))
    #expect(pictures.normal == nil)
    #expect(pictures.multiplied != nil && pictures.lightened != nil)
  }
}
