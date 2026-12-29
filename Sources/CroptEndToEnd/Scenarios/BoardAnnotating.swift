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
      _ = try await user.control("Text “lava” on image 2", in: board)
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
      user.losesBoard = true
    },
  ]
}

extension CGRect {
  /// A place inside, from 0 to 1 to the right and upwards.
  fileprivate func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: minX + width * x, y: minY + height * y)
  }
}
