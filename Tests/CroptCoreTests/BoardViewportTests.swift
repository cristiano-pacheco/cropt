import CoreGraphics
import CroptCore
import Testing

/// What part of the Board its window shows. The user works in a window with room for 1000 × 700
/// points.
@MainActor
@Suite("Zooming and panning on the Board")
struct BoardViewportTests {
  private static let room = CGRect(x: 0, y: 0, width: 1000, height: 700)
  private let cropt = InMemoryCropt()
  private var board: Board { cropt.controller.board }
  /// Where the page is in the window.
  private var page: CGRect { board.viewport.windowRect(of: board.scene.page) }

  private func open(_ sizes: [(width: Int, height: Int)]) async throws {
    await cropt.controller.perform(.openBoard)
    board.windowHasRoom(for: Self.room.size, screenScale: 2)
    try await add(sizes)
  }

  private func add(_ sizes: [(width: Int, height: Int)]) async throws {
    try await cropt.addToBoard(sizes.map { ImageFile(try image($0.width, $0.height)) })
  }

  private func image(_ width: Int, _ height: Int) throws -> CGImage {
    try KnownImage.make(
      width: width, height: height, filledWith: CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1),
      in: try #require(CGColorSpace(name: CGColorSpace.sRGB)))
  }

  private func isInMiddle(_ rect: CGRect) -> Bool {
    abs(rect.midX - Self.room.midX) <= 0.5 && abs(rect.midY - Self.room.midY) <= 0.5
  }

  // MARK: Fit

  @Test("The Board opens with everything in the middle of the window")
  func opensFitted() async throws {
    try await open([(1400, 900), (1400, 900)])

    #expect(board.viewport.isFitted)
    #expect(Self.room.contains(page) && isInMiddle(page))
    // As large as fits: it has the same space on the left and right as the Editor.
    #expect(abs(page.minX - 32) <= 0.5)
  }

  @Test("Small images are shown at 100%, one point for each of the screen")
  func smallImages() async throws {
    try await open([(100, 80)])

    #expect(board.viewport.zoom == 1)
    #expect(page.size == CGSize(width: 196, height: 176) && isInMiddle(page))
  }

  @Test("100% does not depend on the pixels of an image")
  func actualSize() async throws {
    await cropt.controller.perform(.openBoard)
    board.windowHasRoom(for: Self.room.size, screenScale: 1)
    try await cropt.addToBoard([
      ImageFile(image(3000, 1600), pixelsPerPoint: 2)
    ])
    #expect(board.viewport.zoom < 1)

    board.zoom(.exactly(1))

    let image = try #require(board.scene.pictures.first)
    #expect(board.viewport.windowRect(of: image.frame).size == CGSize(width: 1500, height: 800))
  }

  @Test("While everything is fitted, it stays fitted in a window of another size")
  func resizeFitted() async throws {
    try await open([(1400, 900)])
    board.windowHasRoom(for: CGSize(width: 600, height: 400), screenScale: 2)

    #expect(CGRect(x: 0, y: 0, width: 600, height: 400).contains(page))
    #expect(abs(page.midX - 300) <= 0.5 && abs(page.midY - 200) <= 0.5)
  }

  @Test("Once the user has zoomed, a window of another size moves nothing")
  func resizeZoomed() async throws {
    try await open([(1400, 900)])
    board.zoom(.exactly(2))
    let before = page
    board.windowHasRoom(for: CGSize(width: 900, height: 600), screenScale: 2)

    #expect(page == before && !board.viewport.isFitted)
  }

  @Test("New images are shown, wherever the user was looking")
  func newImages() async throws {
    try await open([(800, 600)])
    board.zoom(.exactly(4))
    try await add([(800, 600)])

    #expect(board.viewport.isFitted && Self.room.contains(page))
  }

  @Test("The Board opens fitted again, but does not move when it only comes forward")
  func openAgain() async throws {
    try await open([(1400, 900)])
    board.zoom(.exactly(2))
    let before = page
    cropt.boardWindow.otherAppComesForward()
    await cropt.controller.perform(.openBoard)
    #expect(page == before)

    cropt.boardWindow.closeFromTitleBar()
    await cropt.controller.perform(.openBoard)
    #expect(board.viewport.isFitted && Self.room.contains(page))
  }

  @Test("Nothing moves under a drag, and after the drop and after undo everything is shown again")
  func dragWhileFitted() async throws {
    try await open([(800, 500), (800, 500)])
    board.choose(.free)
    let before = board.viewport
    let image = try #require(board.scene.pictures.first)
    let start = CGPoint(x: image.frame.midX, y: image.frame.midY)

    board.press(at: start, zoom: before.zoom)
    board.drag(to: CGPoint(x: start.x - 900, y: start.y), zoom: before.zoom)
    board.windowHasRoom(for: Self.room.size, screenScale: 2)
    #expect(board.viewport == before)

    board.release()
    #expect(board.viewport.isFitted && Self.room.contains(page) && isInMiddle(page))
    board.undo()
    #expect(board.viewport == before)
  }

  @Test("A drag at the edge scrolls, and in rows only to the end of the page")
  func scrollAtEdge() async throws {
    try await open([(800, 500), (800, 500)])
    let edge = CGPoint(x: 998, y: 350)
    /// Takes the first image to the edge, and says how far the page went to the left in one second.
    func scrolled(from point: CGPoint = edge) throws -> CGFloat {
      let start = try #require(board.scene.pictures.first).frame
      let zoom = board.viewport.zoom
      board.press(at: CGPoint(x: start.midX, y: start.midY), zoom: zoom)
      #expect(!board.scrollAtEdge(with: point, for: 1), "a press is not yet a drag")
      board.drag(to: board.viewport.boardPoint(at: point), zoom: zoom)
      let before = page.minX
      _ = board.scrollAtEdge(with: point, for: 1)
      defer { board.stepBack() }
      return before - page.minX
    }

    // In rows, and everything is in the window.
    #expect(try scrolled() == 0)
    board.zoom(.exactly(1))
    #expect(try scrolled() > 100)
    // Now the right end of the page is in the window or near it.
    for _ in 1...5 { _ = try scrolled() }
    #expect(abs(page.maxX - Self.room.maxX) <= 1)

    board.choose(.free)
    board.zoom(.fit)
    #expect(try scrolled(from: CGPoint(x: 500, y: 350)) == 0)
    let slow = try scrolled()
    board.zoom(.fit)
    #expect(slow > 100)
    #expect(try scrolled(from: CGPoint(x: 1040, y: 350)) > slow)
  }

  @Test("Once the user has zoomed, a change moves nothing, but an empty Board is fitted")
  func changeWhileZoomed() async throws {
    try await open([(800, 500), (800, 500)])
    board.zoom(.exactly(1))
    let before = board.viewport
    board.choose(.column)
    #expect(board.viewport == before)

    board.selectAll()
    board.deleteSelection()
    #expect(board.viewport.isFitted)
  }

  // MARK: Zoom

  @Test("Zooming keeps the place under the pointer still")
  func zoomAroundPointer() async throws {
    try await open([(1400, 900)])
    let pointer = CGPoint(x: 310, y: 420)
    let place = board.viewport.boardPoint(at: pointer)

    for step in 1...200 { board.zoom(.exactly(0.5 + CGFloat(step) * 0.011), around: pointer) }

    let now = board.viewport.windowRect(of: CGRect(origin: place, size: .zero)).origin
    // Half a pixel of this screen, however many steps it takes.
    #expect(abs(now.x - pointer.x) <= 0.26 && abs(now.y - pointer.y) <= 0.26, "\(now)")
    #expect(abs(board.viewport.zoom - 2.7) < 0.001)
  }

  @Test("The keys zoom around the middle, in the steps of the Editor")
  func steps() async throws {
    try await open([(400, 300)])
    let middle = CGPoint(x: Self.room.midX, y: Self.room.midY)
    let place = board.viewport.boardPoint(at: middle)

    var zooms: [CGFloat] = []
    for change in [ZoomChange.larger, .larger, .smaller, .smaller, .smaller] {
      board.zoom(change)
      zooms.append(board.viewport.zoom)
    }

    #expect(zooms == [1.5, 2, 1.5, 1, 0.75])
    let now = board.viewport.windowRect(of: CGRect(origin: place, size: .zero)).origin
    #expect(abs(now.x - middle.x) <= 0.26 && abs(now.y - middle.y) <= 0.26)
    #expect(!board.viewport.isFitted)
    board.zoom(.fit)
    #expect(board.viewport.isFitted && board.viewport.zoom == 1)
  }

  @Test("The zoom has the limits of the Editor, and all of a huge Board is always allowed")
  func limits() async throws {
    try await open([(400, 300)])
    board.zoom(.exactly(100))
    #expect(board.viewport.zoom == 8)
    board.zoom(.exactly(0))
    #expect(board.viewport.zoom == 0.1)

    try await add([(30_000, 20)])
    let whole = board.viewport.zoom
    #expect(whole < 0.1)
    board.zoom(.larger)
    board.zoom(.exactly(0.0001))
    #expect(board.viewport.zoom == whole)
  }

  // MARK: Pan

  @Test("Panning moves everything by the same distance")
  func pan() async throws {
    try await open([(1400, 900)])
    let before = page
    board.pan(by: CGVector(dx: 40, dy: -25))

    #expect(page.size == before.size)
    #expect(abs(page.minX - before.minX - 40) <= 0.5 && abs(page.minY - before.minY + 25) <= 0.5)
    #expect(!board.viewport.isFitted)
  }

  @Test("Some of the Board always stays in the window", arguments: [0.1, 1, 8] as [CGFloat])
  func panFar(zoom: CGFloat) async throws {
    try await open([(1400, 900), (300, 200)])
    board.zoom(.exactly(zoom))
    for (x, y) in [(1, 1), (1, -1), (-1, -1), (-1, 1)] as [(CGFloat, CGFloat)] {
      board.pan(by: CGVector(dx: x * 1e6, dy: y * 1e6))
      let images = board.scene.pictures.map { board.viewport.windowRect(of: $0.frame) }
      let all = images.reduce(CGRect.null) { $0.union($1) }
      let seen = all.intersection(Self.room)
      #expect(seen.width >= 20 && seen.height >= 20, "\(seen)")
    }
  }

  @Test("A double tap shows the image under the pointer, and then everything again")
  func showOneImage() async throws {
    try await open([(1400, 900), (1400, 900)])
    let image = try #require(board.scene.pictures.last)
    let pointer = CGPoint(x: board.viewport.windowRect(of: image.frame).midX, y: 350)

    board.showImage(at: pointer)
    let frame = board.viewport.windowRect(of: image.frame)
    #expect(Self.room.contains(frame) && isInMiddle(frame) && !board.viewport.isFitted)

    board.showImage(at: CGPoint(x: 500, y: 350))
    #expect(board.viewport.isFitted && Self.room.contains(page))
  }

  // MARK: The rest

  @Test("Zoom and pan change nothing in the Export")
  func export() async throws {
    try await open([(300, 200), (120, 90)])
    let before = try await KnownImage.rows(of: cropt.copyBoard())
    board.zoom(.exactly(3), around: CGPoint(x: 10, y: 10))
    board.pan(by: CGVector(dx: -80, dy: 33))

    #expect(try await KnownImage.rows(of: cropt.copyBoard()) == before)
  }

  @Test("An empty Board has nothing to zoom or pan")
  func empty() async {
    await cropt.controller.perform(.openBoard)
    board.windowHasRoom(for: Self.room.size, screenScale: 2)
    let before = board.viewport
    board.zoom(.larger)
    board.zoom(.exactly(4))
    board.pan(by: CGVector(dx: 50, dy: 50))
    board.showImage(at: CGPoint(x: 5, y: 5))
    #expect(board.viewport == before)
  }

  @Test("At 100% the pixels of an image lie on those of the screen")
  func wholePixels() async throws {
    try await open([(301, 201)])
    board.pan(by: CGVector(dx: 0.3, dy: 0.7))
    let corner = CGPoint(x: page.minX * 2, y: page.minY * 2)
    #expect(corner == CGPoint(x: corner.x.rounded(), y: corner.y.rounded()))
  }
}
