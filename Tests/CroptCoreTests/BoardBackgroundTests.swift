import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("The background of the Board, Clear, and what a restart keeps")
struct BoardBackgroundTests {
  private let story = BoardStory()
  private var board: Board { story.board }

  private func corner(of image: CGImage) throws -> KnownImage.Pixel {
    try #require(KnownImage.rows(of: image).first?.first)
  }

  // MARK: Backgrounds

  @Test("The page is white at first, and the other colours fill all of it")
  func colours() async throws {
    try await story.add([(100, 80)])
    #expect(board.summary.background == .white)
    #expect(BoardBackground.allCases == [.white, .lightGrey, .dark, .transparent])
    let white = try corner(of: try await story.cropt.copyBoard())
    #expect(white == KnownImage.Pixel(red: 255, green: 255, blue: 255))

    board.setBackground(.lightGrey)
    let grey = try corner(of: try await story.cropt.copyBoard())
    board.setBackground(.dark)
    let dark = try corner(of: try await story.cropt.copyBoard())

    #expect((200..<250).contains(grey.red) && (200..<250).contains(grey.blue))
    #expect(dark.red < 60 && dark.blue < 60)
    #expect(try await story.places() == [0: CGRect(x: 0, y: 0, width: 100, height: 80)])
  }

  @Test("A transparent background stays transparent in a PNG, and the image stays opaque")
  func transparentPNG() async throws {
    try await story.add([(100, 80)])
    board.setBackground(.transparent)

    let alphas = try KnownImage.alphas(of: try await story.cropt.copyBoard())

    #expect(alphas[0][0] == 0)
    #expect(alphas[48 + 40][48 + 50] == 255)
    #expect((1..<255).contains(alphas[48 + 82][48 + 50]), "The shadow lets the page show through")
  }

  @Test("A transparent background becomes white in a JPG")
  func transparentJPG() async throws {
    story.cropt.controller.settings[.imageFormat] = .jpg
    try await story.add([(100, 80)])
    board.setBackground(.transparent)

    await story.cropt.controller.perform(.save)

    let saved = try #require(story.cropt.saveFolders.files.values.first)
    let rows = try KnownImage.rows(of: KnownImage.decode(saved))
    #expect(min(rows[0][0].red, rows[0][0].green, rows[0][0].blue) > 250)
    #expect(rows[48 + 40][48 + 50].red < 20, "The image is still there")
  }

  @Test("No white line shines through around an image on a dark page")
  func cornersOnDark() async throws {
    try await story.add([(100, 80)])
    board.setBackground(.dark)

    let rows = try KnownImage.rows(of: try await story.cropt.copyBoard())

    // The images have no red, and the page has little.
    #expect(rows.joined().map(\.red).max() ?? 255 < 60)
  }

  @Test("A background is one step to undo, and makes another Export")
  func undoBackground() async throws {
    try await story.add([(100, 80)])
    let before = try corner(of: try await story.cropt.copyBoard())

    board.setBackground(.dark)
    board.setBackground(.dark)
    #expect(try corner(of: try await story.cropt.copyBoard()) != before)
    board.undo()

    #expect(board.summary.background == .white)
    #expect(try corner(of: try await story.cropt.copyBoard()) == before)
    board.redo()
    #expect(board.summary.background == .dark)
  }

  // MARK: Clear

  @Test("Clear empties the Board without a question, and one undo brings everything back")
  func clear() async throws {
    try await story.add([(100, 80), (100, 80), (100, 80)])
    board.choose(.column)
    board.setBackground(.dark)
    board.selectAll()
    let before = try await story.places()

    board.clear()

    #expect(board.summary.isEmpty && !board.summary.hasSelection)
    #expect(story.cropt.user.messages.isEmpty)
    #expect(board.summary.layout == .column && board.summary.background == .dark)

    board.undo()
    #expect(try await story.places() == before)
    #expect(board.summary.background == .dark)
  }

  @Test("Clear on an empty Board is no step to undo")
  func clearNothing() {
    board.clear()
    #expect(!board.canUndo)
  }

  // MARK: After a restart

  @Test(
    "The layout chosen last also arranges the images after a restart",
    arguments: [
      (BoardLayout.row, [[0, 1, 2, 3]]), (.column, [[0], [1], [2], [3]]),
    ])
  func restart(_ layout: BoardLayout, rows: [[Int]]) async throws {
    let settings = InMemorySettings()
    let earlier = BoardStory(cropt: InMemoryCropt(settings: settings))
    try await earlier.add([(100, 80)])
    earlier.board.choose(layout)

    let later = BoardStory(cropt: InMemoryCropt(settings: settings))
    #expect(later.board.summary.layout == layout)
    #expect(later.board.summary.isEmpty && !later.board.canUndo)
    try await later.add([(100, 80), (100, 80), (100, 80), (100, 80)])
    #expect(try await later.rows() == rows)
  }

  @Test("After a restart in Free, new images still arrive in the last tidy layout")
  func restartInFree() async throws {
    let settings = InMemorySettings()
    let earlier = BoardStory(cropt: InMemoryCropt(settings: settings))
    try await earlier.add([(100, 80)])
    earlier.board.choose(.column)
    earlier.board.choose(.free)

    let later = BoardStory(cropt: InMemoryCropt(settings: settings))
    try await later.add([(100, 80), (100, 80)])
    #expect(later.board.summary.layout == .free)
    #expect(try await later.rows() == [[0], [1]])
  }

  @Test("A layout that was undone is not the one that a restart keeps")
  func restartAfterUndo() async throws {
    let settings = InMemorySettings()
    let earlier = BoardStory(cropt: InMemoryCropt(settings: settings))
    try await earlier.add([(100, 80)])
    earlier.board.choose(.row)
    earlier.board.choose(.column)
    earlier.board.undo()

    #expect(InMemoryCropt(settings: settings).controller.board.summary.layout == .row)
  }
}
