import AppKit

@testable import CroptApp
@testable import CroptCore

/// The tools of the Editor on the Board.
extension Scenario {
  static let boardAnnotating = [
    Scenario("Annotate an image on the Board, write on it and move it") { user in
      let board = try await user.openBoardWithPlainImages(2)
      let plain = try await user.copyOfBoard()
      let tool = try await user.control("Arrow (A)", in: board)
      try check(tool.help, is: "Arrow (A)", "the tooltip of the Arrow")

      await user.type("a")
      let first = board.imagesOnBoard[0].frame
      let (start, end) = (first.point(0.2, 0.2), first.point(0.8, 0.7))
      await user.drag(from: start, to: end, in: board)
      let arrow = try await user.control("Arrow on image 1", in: board)
      try check(first.contains(arrow.center), "the Arrow lies on its image")
      let annotated = try await user.copyOfBoard()
      // Its middle, behind the margin of the page.
      let scale = Int(user.mac.screen.scale)
      let (x, y) = ((48 + 60) * scale, (48 + 55) * scale)
      try check(annotated[x, y] != plain[x, y], "the Arrow is in the Export")

      // Letters and ⌘V go to the text, and not to the tools or the Board.
      await user.type("t")
      let second = board.imagesOnBoard[1].frame
      await user.click(at: second.point(0.2, 0.4), in: board)
      await user.type("la")
      user.copyInAnotherApp(["va" as NSString])
      await user.pressCommand("v")
      let text = try await user.control("Text “lava” on image 2", in: board)
      user.movePointer(to: text.center, in: board)
      await user.settle()
      try check(QuietMac.cursor == .iBeam, "the pointer over the text being written")
      await user.press(.escape)
      try check(board.imagesOnBoard.count, is: 2, "the images after typing")

      // The Arrow goes with its image.
      await user.type("v")
      let distance = arrow.center.x - first.midX
      await user.drag(
        from: first.point(0.9, 0.15), to: board.imagesOnBoard[1].frame.point(0.95, 0.15), in: board)
      let moved = try await user.control("Arrow on image 2", in: board)
      try check(
        abs(moved.center.x - board.imagesOnBoard[1].frame.midX - distance) < 1,
        "the Arrow is at the same place of its image")
      await user.pressCommand("z")

      // From its middle, without its image, and then away.
      await user.click(at: arrow.center, in: board)
      try await user.click("Delete (⌫)", in: board)
      try check(
        !board.controls.contains { $0.name == "Arrow on image 1" }, "the Arrow after Delete")
      try check(board.imagesOnBoard.count, is: 2, "the images after Delete")
      await user.pressCommand("z")
      _ = try await user.control("Arrow on image 1", in: board)
      user.losesBoard = true
    },

    Scenario("Hide something across two images of the Board, and light a part of one") { user in
      let board = try await user.openBoardWithPlainImages(2)
      for tool in ["Redaction (B)", "Filled Rectangle (F)", "Spotlight (S)"] {
        try check(try await user.control(tool, in: board).help, is: tool, "the tooltip")
      }
      let (first, second) = (board.imagesOnBoard[0].frame, board.imagesOnBoard[1].frame)

      // Beside the images there is nothing to hide.
      await user.type("b")
      await user.drag(
        from: CGPoint(x: first.minX, y: first.minY - 34),
        to: CGPoint(x: first.midX, y: first.minY - 12), in: board)
      try check(
        !board.controls.contains { $0.name.hasPrefix("Redaction on") }, "a Redaction beside them")

      await user.drag(from: first.point(0.5, 0.15), to: second.point(0.5, 0.35), in: board)
      _ = try await user.control("Redaction on image 1", in: board)
      _ = try await user.control("Redaction on image 2", in: board)
      await user.type("f")
      await user.drag(from: first.point(0.5, 0.5), to: second.point(0.5, 0.7), in: board)
      _ = try await user.control("Filled Rectangle on image 1", in: board)
      _ = try await user.control("Filled Rectangle on image 2", in: board)
      await user.type("s")
      await user.drag(from: first.point(0.1, 0.1), to: first.point(0.7, 0.6), in: board)
      _ = try await user.control("Spotlight on image 1", in: board)
      await user.type("v")
      await user.press(.escape)

      // One step for all parts.
      await user.pressCommand("z")
      await user.pressCommand("z")
      try check(
        !board.controls.contains { $0.name.hasPrefix("Filled Rectangle on") },
        "the Filled Rectangle after undo")
      user.losesBoard = true
    },

    Scenario("Link two images on the Board, and write a title in the empty space") { user in
      let board = try await user.openBoardWithPlainImages(2)
      var images = board.imagesOnBoard.map(\.frame)
      await user.type("a")
      await user.drag(from: images[0].point(0.5, 0.5), to: images[1].point(0.5, 0.5), in: board)
      _ = try await user.control("Arrow from image 1 to image 2", in: board)
      await user.type("t")
      await user.click(at: images[0].point(0, 2), in: board)
      await user.type("Steps")
      await user.press(.escape)
      _ = try await user.control("Text “Steps” on the Board", in: board)
      let before = try await user.copyOfBoard()
      images = board.imagesOnBoard.map(\.frame)
      // From the first place in the row, because the window can bring a larger page to its middle.
      @MainActor func distance(to name: String) async throws -> CGVector {
        let one = try await user.control(name, in: board)
        let first = board.imagesOnBoard[0].frame
        return CGVector(dx: one.center.x - first.minX, dy: one.center.y - first.minY)
      }
      let title = try await distance(to: "Text “Steps” on the Board")
      let link = try await distance(to: "Arrow from image 1 to image 2")

      // The images change places. The Arrow turns with them, and the title stays.
      await user.type("v")
      await user.drag(from: images[0].point(0.1, 0.1), to: images[1].point(0.95, 0.1), in: board)
      let turned = try await distance(to: "Arrow from image 2 to image 1")
      try check(abs(turned.dx - link.dx) < 1, "the Arrow is between the images")
      let kept = try await distance(to: "Text “Steps” on the Board")
      try check(
        abs(kept.dx - title.dx) < 1 && abs(kept.dy - title.dy) < 1,
        "the title stays where it is")
      let after = try await user.copyOfBoard()
      try check(
        before.width == after.width && before.height == after.height, "the page keeps its size")
    },

    Scenario("Pictures of what is hidden on the Board", showing: .light) { user in
      let board = try await user.openBoardWithPlainImages(2)
      let (first, second) = (board.imagesOnBoard[0].frame, board.imagesOnBoard[1].frame)
      await user.type("b")
      let hidden = [first.point(0.5, 0.1), second.point(0.5, 0.35)]
      await user.drag(from: hidden[0], to: hidden[1], in: board)
      await user.type("f")
      await user.drag(from: first.point(0.5, 0.55), to: second.point(0.5, 0.75), in: board)
      await user.type("s")
      await user.drag(from: first.point(0.1, 0.2), to: first.point(0.7, 0.9), in: board)
      await user.type("v")
      await user.press(.escape)
      user.leaveBoard(board)
      // The colours of a Redaction are random.
      let random = CGRect(
        x: hidden[0].x, y: min(hidden[0].y, hidden[1].y), width: hidden[1].x - hidden[0].x,
        height: abs(hidden[1].y - hidden[0].y)
      ).insetBy(dx: -4, dy: -4)
      try await user.checkPicture(of: board, as: "board/hidden", random: random)
      user.losesBoard = true
    },

    Scenario("Pictures of Annotations on the Board", showing: .light) { user in
      let board = try await user.openBoardWithPlainImages(2)
      let images = board.imagesOnBoard.map(\.frame)
      await user.type("p")
      await user.drag(from: images[1].point(0.1, 0.8), to: images[1].point(0.6, 0.9), in: board)
      await user.type("t")
      await user.click(at: images[1].point(0.1, 0.35), in: board)
      await user.type("Hamburg")
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/typing")
      await user.press(.escape)
      await user.type("a")
      await user.drag(from: images[0].point(0.2, 0.8), to: images[0].point(0.8, 0.3), in: board)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/arrow")

      // Above both images: a link, Counters on it, a Highlighter and a title.
      await user.drag(from: images[0].point(0.3, 0.4), to: images[1].point(0.3, 0.6), in: board)
      await user.type("n")
      for image in images { await user.click(at: image.point(0.8, 0.8), in: board) }
      await user.type("h")
      await user.drag(from: images[0].point(0.4, 0.15), to: images[1].point(0.4, 0.15), in: board)
      await user.type("t")
      await user.click(at: images[0].point(0, 2), in: board)
      await user.type("Steps")
      await user.press(.escape)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/linked")
      user.losesBoard = true
    },
  ]
}

extension CGRect {
  /// A place inside, from 0 to 1 to the right and upwards.
  func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: minX + width * x, y: minY + height * y)
  }
}
