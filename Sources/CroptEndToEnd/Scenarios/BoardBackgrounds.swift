import AppKit

@testable import CroptApp
@testable import CroptCore

/// The background of the Board, and Clear.
extension Scenario {
  static let boardBackgrounds = [
    Scenario("Choose a background for the Board, clear it and undo") { user in
      let board = try await user.openBoardWithPlainImages(2)
      let slot = try await user.control("Background", in: board)
      try check(slot.role, is: "AXButton", "the role of the background")
      try check(slot.value as? String, is: "White", "the background at the start")
      try check(slot.help, is: "Background", "the tooltip of the background")
      let white = try await user.copyOfBoard()

      try await user.click("Background", in: board)
      try await user.click("Transparent", in: board)
      try check(
        await user.control("Background", in: board).value as? String, is: "Transparent",
        "the background")
      let clear = try await user.copyOfBoard()
      try check(clear[0, 0].alpha, is: 0, "the corner of a transparent Export")

      // The keyboard alone chooses the one before it.
      try await user.click("Background", in: board)
      await user.press(.up)
      await user.press(.up)
      await user.press(.enter)
      try check(
        await user.control("Background", in: board).value as? String, is: "Dark", "after the keys")
      await user.pressCommand("z")
      await user.pressCommand("z")
      try check(await user.copyOfBoard(), is: white, "the Board after undo")

      let button = try await user.control("Clear", in: board)
      try check(button.role, is: "AXButton", "the role of Clear")
      try check(button.help?.contains("Undo") == true, "the tooltip of Clear says how to go back")
      try await user.click("Clear", in: board)
      try check(board.imagesOnBoard.count, is: 0, "the images after Clear")
      await user.pressCommand("z")
      try check(await user.copyOfBoard(), is: white, "the Board after Clear and undo")
    },

    Scenario("Pictures of the backgrounds of the Board", showing: .light) { user in
      let board = try await user.openBoardWithPlainImages(3)
      try await user.click("Background", in: board)
      let top = CGRect(
        x: board.frame.maxX - 520, y: board.frame.maxY - 260, width: 520, height: 260)
      try await user.checkPicture(of: board, as: "board/backgrounds", part: top)
      try await user.click("Dark", in: board)
      await user.click(at: board.imagesOnBoard[0].frame.center, in: board)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/dark")
      try await user.click("Background", in: board)
      try await user.click("Transparent", in: board)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/transparent")
      user.losesBoard = true
    },
  ]
}
