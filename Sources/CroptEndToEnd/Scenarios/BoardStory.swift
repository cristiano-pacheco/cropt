import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// The Board from the first Capture to the file, as somebody uses it to explain something.
  static let boardStory = [
    Scenario("Tell a story on the Board, from two Captures to one file") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      user.capturesToLose = 2
      let scale = user.mac.screen.scale
      _ = try await user.captureArea(CGRect(x: 100, y: 100, width: 200, height: 160))
      _ = try await user.captureArea(CGRect(x: 400, y: 200, width: 200, height: 160))
      try await user.click("More", in: user.thumbnails[0], choosing: "Add All to Board")
      let board = try await user.window("Board")
      try await user.wait(for: "2 images on the Board") { board.imagesOnBoard.count == 2 }

      // One colour stands for the secret, so it is easy to look for.
      let secret = 0x702020
      try user.writeImage(
        .plain(secret, width: Int(200 * scale), height: Int(160 * scale)), as: "secret.png",
        pixelsPerPoint: scale)
      try await user.addToBoard(["secret.png"], in: board, count: 3)
      try await user.click("Column", in: board)
      try check(Set(board.imagesOnBoard.map(\.frame.minX)).count, is: 1, "the columns")
      try await user.click("Row", in: board)
      try check(Set(board.imagesOnBoard.map(\.frame.maxY)).count, is: 1, "the rows")
      let row = try await user.copyOfBoard()
      try check(row.firstPlace(of: secret) != nil, "the secret shows at first")

      // Half as large, by its corner.
      try await user.click("Free", in: board)
      let last = board.imagesOnBoard[2].frame
      await user.click(at: last.center, in: board)
      await user.drag(
        from: CGPoint(x: last.maxX, y: last.minY), to: CGPoint(x: last.midX, y: last.midY),
        in: board)
      try check(board.imagesOnBoard[2].frame.width, is: last.width / 2, "the width of the image")

      await user.type("a")
      let images = board.imagesOnBoard.map(\.frame)
      await user.drag(from: images[0].point(0.7, 0.3), to: images[1].point(0.3, 0.3), in: board)
      _ = try await user.control("Arrow from image 1 to image 2", in: board)
      await user.type("f")
      await user.drag(from: images[2].point(-0.1, -0.1), to: images[2].point(1.1, 1.1), in: board)
      await user.type("v")
      await user.press(.escape)

      let copy = try await user.copyOfBoard()
      // The Filled Rectangle reaches a little beyond the small image.
      try check(copy.width, is: row.width - Int((100 - 10) * scale), "the width of the story")
      try check(copy.firstPlace(of: secret) == nil, "the secret is hidden")
      try await user.click("Save", in: board)
      try check(try await user.savedPicture(), is: copy, "the file")
      try check(user.thumbnails.count, is: 2, "the Thumbnails that stay")
    }
  ]
}
