import AppKit

@testable import CroptApp
@testable import CroptCore

/// The crop of the Editor on one image of the Board.
extension Scenario {
  static let boardCropping = [
    Scenario("Crop one image on the Board, and widen it again") { user in
      let board = try await user.openBoardWithPlainImages(2)
      try await user.click("Free", in: board)
      let before = board.imagesOnBoard.map(\.frame)
      let whole = try await user.copyOfBoard()
      let tool = try await user.control("Crop (C)", in: board)
      try check(tool.help, is: "Crop (C)", "the tooltip of the crop tool")

      await user.click(at: before[0].point(0.5, 0.5), in: board)
      await user.type("c")
      await user.drag(from: before[0].point(0.25, 0.25), to: before[0].point(0.75, 0.75), in: board)
      try await user.click("Apply", in: board)
      let cropped = board.imagesOnBoard.map(\.frame)
      try check(abs(cropped[0].width - before[0].width / 2) < 2, "half of the width is left")
      try check(
        abs(cropped[0].midX - cropped[1].midX - before[0].midX + before[1].midX) < 2,
        "what is left keeps its place beside the other image")
      try check(cropped[1].size == before[1].size, "the other image keeps its size")
      let copy = try await user.copyOfBoard()
      try check(copy.width < whole.width, "the Export has no room for what was cut")

      // Escape leaves the crop as it was, and Reset with Return brings everything back.
      await user.type("c")
      try await user.click("Reset", in: board)
      await user.press(.escape)
      try check(board.imagesOnBoard[0].frame.size == cropped[0].size, "Escape cancels")
      try await user.click("Crop (C)", in: board)
      try await user.click("Reset", in: board)
      await user.press(.enter)
      try check(
        abs(board.imagesOnBoard[0].frame.width - before[0].width) < 2, "all of the image is back")
      // The Board is again what the user copied at the start, so quitting asks nothing.
    },

    Scenario("Pictures of a crop on the Board", showing: .light) { user in
      let board = try await user.openBoardWithPlainImages(2)
      let image = board.imagesOnBoard[0].frame
      await user.click(at: image.point(0.5, 0.5), in: board)
      await user.type("c")
      await user.drag(from: image.point(0.25, 0.25), to: image.point(0.75, 0.8), in: board)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/cropping")
      await user.press(.enter)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/cropped")
      user.losesBoard = true
    },
  ]
}
