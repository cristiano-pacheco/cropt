import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// The Board: images come in, and one image leaves.
  static let board = [
    Scenario("Add files to the Board, copy and save one image") { user in
      let scale = Int(user.mac.screen.scale)
      guard let first = Picture.ofPlaces(width: 200 * scale, height: 160 * scale),
        let second = Picture.ofPlaces(width: 120, height: 160)
      else { throw Failure("there is no image") }
      try user.writeImage(first, as: "first.png", pixelsPerPoint: user.mac.screen.scale)
      try user.writeImage(second, as: "second.png", pixelsPerPoint: 1)
      let board = try await user.openBoard()
      try check(board.isKeyWindow, "the Board has the keyboard")
      try await user.addToBoard(["first.png", "second.png"], in: board, count: 2)
      // What happens to the files now does not matter.
      try FileManager.default.removeItem(
        at: user.mac.imageFiles.folder.appending(component: "first.png"))

      await user.pressCommand("c")
      let copy = try await user.copiedPicture()
      try check(copy.width, is: (48 + 200 + 24 + 120 + 48) * scale, "the width")
      try check(copy.height, is: (48 + 160 + 48) * scale, "the height")
      // Every pixel of the sharpest image, without the corners.
      let inside = CGRect(x: 24, y: 24, width: 200 * scale - 48, height: 160 * scale - 48)
      try check(
        copy.cropped(to: inside.offsetBy(dx: CGFloat(48 * scale), dy: CGFloat(48 * scale))),
        is: first.cropped(to: inside), "the first image")
      try await user.click("Save", in: board)
      try check(await user.savedPicture(), is: copy, "the file")
      _ = try await user.control("Saved", in: board)

      await user.pressCommand("w")
      try check(!board.isVisible, "the Board is closed")
      let place = board.frame
      let again = try await user.openBoard()
      try check(again.frame, is: place, "the place of the window after opening it again")
      try check(again.imagesOnBoard.count, is: 2, "the number of images after opening it again")
      await user.pressCommand("s")
      try check(await user.savedPicture(number: 2), is: copy, "the file after opening it again")
    },

    Scenario("The Export of the Board looks like its window") { user in
      let scale = Int(user.mac.screen.scale)
      guard let sharp = Picture.ofPlaces(width: 200 * scale, height: 160 * scale),
        let plain = Picture.ofPlaces(width: 120, height: 160)
      else { throw Failure("there is no image") }
      try user.writeImage(sharp, as: "sharp.png", pixelsPerPoint: user.mac.screen.scale)
      try user.writeImage(plain, as: "plain.png", pixelsPerPoint: 1)
      let board = try await user.openBoard()
      try await user.addToBoard(["sharp.png", "plain.png"], in: board, count: 2)
      await user.pressCommand("c")
      let copy = try await user.copiedPicture()

      // At 100% each pixel of the Export has one in the window.
      guard let image = board.imagesOnBoard.first?.frame else {
        throw Failure("there is no image on the Board")
      }
      try check(image.size, is: CGSize(width: 200, height: 160), "the size on screen")
      let size = CGSize(width: copy.width / scale, height: copy.height / scale)
      let page = CGRect(
        x: image.minX - 48, y: image.maxY + 48 - size.height, width: size.width,
        height: size.height)
      try await user.waitUntilBackgroundRests()
      guard let shown = user.drawing(of: board, part: page) else {
        throw Failure("the window was not drawn")
      }
      Evidence.save(["window": shown, "export": copy])
      try check(
        PictureComparison(shown, with: copy).difference ?? "the same", is: "the same",
        "the window, compared with the Export,")
    },

    Scenario("Add a file to the Board that is no image") { user in
      guard let picture = Picture.ofPlaces(width: 200, height: 160) else {
        throw Failure("there is no image")
      }
      try user.writeImage(picture, as: "good.png", pixelsPerPoint: 1)
      try Data("no image".utf8).write(
        to: user.mac.imageFiles.folder.appending(component: "notes.txt"))
      let board = try await user.openBoard()
      user.mac.imageFiles.choice = ["notes.txt", "good.png"]
      await user.pressCommand("o")
      try await user.answer("Cropt could not add “notes.txt”", .no)
      try check(
        await user.control("Image 1 of 1", in: board).role, is: "AXImage", "the role of an image")
      for (name, key) in [("Add Images", "⌘O"), ("Save", "⌘S"), ("Copy", "⌘C")] {
        let button = try await user.control(name, in: board)
        try check(button.role, is: "AXButton", "the role of \(name)")
        try check(button.help?.contains(key) == true, "the tooltip of \(name) has its key")
      }
      try check(board.namelessControls, is: [], "the controls without a name")

      // A copy that fails says so, and the Board stays.
      user.mac.clipboard.refusesImages = true
      try await user.click("Copy", in: board)
      try await user.answer("Cropt could not copy the Board", .no)
      _ = try await user.control("Copy", in: board)
      user.mac.clipboard.refusesImages = false
      user.losesBoard = true
    },

    Scenario("Send all Captures to the Board from the menu of a Thumbnail") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let scale = Int(user.mac.screen.scale)
      let first = try await user.captureArea(CGRect(x: 100, y: 100, width: 200, height: 160))
      // As high as the first one, or the rows of the Board would make one of them smaller.
      _ = try await user.captureArea(CGRect(x: 400, y: 200, width: 120, height: 160))
      let editor = try await user.edit()
      try await editor.choose("Redaction")
      try await editor.drag(from: .zero, to: CGPoint(x: 120 * scale, y: 160 * scale))
      try await user.click("Copy", in: editor)
      let edited = try await user.copiedPicture()

      try await user.click("More", in: user.thumbnail(), choosing: "Add All to Board")
      let board = try await user.window("Board")
      try await user.wait(for: "2 images on the Board") { board.imagesOnBoard.count == 2 }
      try check(board.isKeyWindow, "the Board has the keyboard")
      try check(
        board.imagesOnBoard.map(\.frame.size),
        is: [CGSize(width: 200, height: 160), CGSize(width: 120, height: 160)],
        "the sizes on screen")
      try await user.wait(for: "both Thumbnails") { user.thumbnails.count == 2 }
      await user.pressCommand("s")
      let copy = try await user.savedPicture()
      for (picture, left) in [(first, 48), (edited, 48 + 200 + 24)] {
        // Without the round corners.
        let inside = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
          .insetBy(dx: CGFloat(12 * scale), dy: CGFloat(12 * scale))
        try check(
          copy.cropped(
            to: inside.offsetBy(dx: CGFloat(left * scale), dy: CGFloat(48 * scale))),
          is: picture.cropped(to: inside), "the image \(left) points from the left")
      }

      // What happens to the Captures now does not matter.
      try await user.click("More", in: user.thumbnails[0], choosing: "Close All")
      try await user.wait(for: "the Thumbnails to leave") { user.thumbnails.isEmpty }
      try await user.chooseFromMenuBar("Recently Closed ▸ Clear Recently Closed")
      await user.pressCommand("s")
      try check(
        await user.savedPicture(number: 2), is: copy, "the Board after closing the Captures")
    },

    Scenario("Pictures of the Board", showing: .light) { user in
      let scale = user.mac.screen.scale
      let board = try await user.openBoard()
      try check(board.namelessControls, is: [], "the controls without a name")
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/empty")
      for (name, area) in [
        ("button.png", ExampleScreen.button),
        ("part.png", CGRect(x: 460, y: 240, width: 480, height: 280)),
        ("page.png", ExampleScreen.light.page),
      ] {
        try user.writeImage(user.mac.screen.picture(at: area), as: name, pixelsPerPoint: scale)
      }
      try await user.addToBoard(["button.png", "part.png"], in: board, count: 2)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/two-images")
      try await user.addToBoard(["page.png"], in: board, count: 3)
      user.leaveBoard(board)
      try await user.checkPicture(of: board, as: "board/fitted")
      board.setContentSize(board.contentMinSize)
      await user.settle()
      try await user.checkPicture(of: board, as: "board/smallest")
      user.losesBoard = true
    },
  ]
}

extension User {
  /// Moves the pointer away from the window.
  func leaveBoard(_ board: NSWindow) {
    movePointer(to: CGPoint(x: 860, y: 1100), in: board)
  }
}
