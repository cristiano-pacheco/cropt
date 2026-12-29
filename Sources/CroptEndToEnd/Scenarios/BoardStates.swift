import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// The Board without a pointer, and in the states that no other scenario shows.
  static let boardStates = [
    // Tab reaches the buttons only with a setting of macOS that quiet mode cannot change, so a person
    // tries that. All of these have a key.
    Scenario("Use the Board with keys and VoiceOver, without a pointer") { user in
      let board = try await user.openBoardWithPlainImages(3)
      try check(board.namelessControls, is: [], "the controls without a name")
      @MainActor
      func selected() -> [Int] {
        board.imagesOnBoard.enumerated().filter { $0.element.isSelected }.map(\.offset)
      }
      let width = Int(120 * user.mac.screen.scale)
      let before = try await user.copyOfBoard()
      await user.press(.right)
      try check(selected(), is: [0], "the image after an arrow key")
      await user.press(.right, .option)
      try check(selected(), is: [1], "the image after ⌥ and an arrow key")
      await user.press(.right)
      try check(selected(), is: [2], "the place of the image after an arrow key")
      await user.pressCommand("d")
      try check(board.imagesOnBoard.count, is: 4, "the images after ⌘D")
      await user.press(.delete)
      try check(board.imagesOnBoard.count, is: 3, "the images after Delete")
      await user.pressCommand("z")
      await user.pressCommand("z")
      await user.pressCommand("z")
      try check(try await user.copyOfBoard(), is: before, "the Board after undo")

      // A crop from the right edge.
      await user.press(.left, .option)
      await user.type("c")
      for _ in 1...3 { await user.press(.left, [.option, .shift]) }
      await user.press(.enter)
      let cropped = try await user.copyOfBoard()
      try check(
        cropped.width < before.width && cropped.width > before.width - width, "the crop is narrower"
      )

      // VoiceOver presses an image and an Annotation instead of clicking them.
      await user.type("a")
      let first = board.imagesOnBoard[0].frame
      await user.drag(from: first.point(0.2, 0.2), to: first.point(0.7, 0.7), in: board)
      await user.type("v")
      for name in ["Image 2 of 3", "Arrow on image 1"] {
        let canvas = board.allViews.first { $0 is BoardCanvas }
        let elements = canvas?.accessibilityChildren()?.compactMap { $0 as? BoardElement } ?? []
        let element = elements.first { $0.accessibilityLabel() == name }
        try check(element?.accessibilityPerformPress() == true, "VoiceOver can press “\(name)”")
        await user.settle()
        try check(
          try await user.control(name, in: board).isSelected, "VoiceOver calls “\(name)” selected")
      }
      await user.press(.delete)
      try check(
        !board.controls.contains { $0.name == "Arrow on image 1" }, "the Arrow after Delete")
      // Cropt asks nothing when it quits: the Board is again as it was copied.
    },

    Scenario("Pictures of the buttons of the Board", showing: .light) { user in
      let board = try await user.openBoardWithPlainImages(2)
      let top = CGRect(
        x: board.frame.maxX - 520, y: board.frame.maxY - 60, width: 520, height: 60)
      try await user.hover(over: "Clear", in: board)
      try await user.checkPicture(of: board, as: "board/hover", part: top)
      let clear = try await user.control("Clear", in: board)
      user.press(at: clear.center, in: board)
      await user.settle()
      try await user.checkPicture(of: board, as: "board/pressed", part: top)
      user.move(to: CGPoint(x: clear.center.x, y: clear.center.y - 300))
      user.release()
      await user.settle()
      try check(board.imagesOnBoard.count, is: 2, "the images after leaving the button")

      user.mac.imageFiles.readingTime = .seconds(4)
      try await user.click("Add Images", in: board)
      user.leaveBoard(board)
      try await Task.sleep(for: .milliseconds(400))
      // The spinner turns.
      let add = try await user.control("Add Images", in: board).frame
      try await user.checkPicture(
        of: board, as: "board/working", part: top,
        random: CGRect(x: add.midX - 12, y: add.midY - 12, width: 24, height: 24))
      try await user.wait(for: "the new images") { board.imagesOnBoard.count == 4 }
      user.losesBoard = true
    },

    Scenario("Pictures of tiny and huge images on the Board", showing: .light) { user in
      let scale = user.mac.screen.scale
      @MainActor
      func write(_ name: String, _ color: Int, _ width: CGFloat, _ height: CGFloat) throws {
        try user.writeImage(
          .plain(color, width: Int(width * scale), height: Int(height * scale)), as: name,
          pixelsPerPoint: scale)
      }
      try write("tiny.png", 0x207020, 4, 4)
      try write("wide.png", 0x203040, 3000, 40)
      try write("tall.png", 0x702020, 300, 3000)
      let board = try await user.openBoard()
      try await user.addToBoard(["tiny.png"], in: board, count: 1)
      await user.pressCommand("a")
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/tiny")
      try await user.addToBoard(["wide.png", "tall.png"], in: board, count: 3)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/huge")
      user.losesBoard = true
    },

    Scenario("Pictures of the Board with Increase Contrast", showing: .light) { user in
      let isOn: @convention(block) (AnyObject) -> Bool = { _ in true }
      MethodReplacement.replace(
        "accessibilityDisplayShouldIncreaseContrast", of: NSWorkspace.self, with: isOn)
      let empty = try await user.openBoard()
      user.leaveBoard(empty)
      try await user.checkPicture(of: empty, as: "contrast/board-empty")
      let board = try await user.openBoardWithPlainImages(3)
      await user.click(at: board.imagesOnBoard[0].frame.center, in: board)
      try await user.click("Background", in: board)
      try await user.checkPicture(of: board, as: "contrast/board")
      user.losesBoard = true
    },
  ]
}
