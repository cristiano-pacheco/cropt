import AppKit

@testable import CroptApp
@testable import CroptCore

/// Selecting, moving and stacking images on the Board.
extension Scenario {
  static let boardArranging = [
    Scenario("Arrange the Board with the picker and by dragging") { user in
      let board = try await user.openBoardWithPlainImages(4)
      try check(board.rowsOfImages, is: [2, 2], "the grid at the start")
      _ = try await user.control("Grid", in: board)

      try await user.click("Column", in: board)
      try check(board.rowsOfImages, is: [1, 1, 1, 1], "the column")
      try await user.click("Two Rows", in: board)
      try check(board.rowsOfImages, is: [2, 2], "the two rows")
      try await user.click("Row", in: board)
      try check(board.rowsOfImages, is: [4], "the row")
      let row = try await user.colorsOnBoard()
      try check(row, is: [0, 1, 2, 3], "the order in the Export")

      // The first image goes behind the second one, and the others make room.
      let first = board.imagesOnBoard[0].frame
      let second = board.imagesOnBoard[1].frame
      await user.drag(
        from: CGPoint(x: first.midX, y: first.midY),
        to: CGPoint(x: second.maxX - 10, y: second.midY), in: board)
      try check(await user.colorsOnBoard(), is: [1, 0, 2, 3], "the order after a drag")
      await user.pressCommand("z")
      try check(await user.colorsOnBoard(), is: row, "the order after undo")
      try await user.click("Redo", in: board)
      try check(await user.colorsOnBoard(), is: [1, 0, 2, 3], "the order after redo")

      // In Free an image goes where the user leaves it, and the page ends around everything.
      try await user.click("Free", in: board)
      let before = board.imagesOnBoard[0].frame
      let zoom = before.width / 120
      await user.drag(
        from: CGPoint(x: before.midX, y: before.midY),
        to: CGPoint(x: before.midX, y: before.midY - 60), in: board)
      let copy = try await user.copyOfBoard()
      try check(
        CGFloat(copy.height), is: ((48 + 100 + 60 / zoom + 48) * user.mac.screen.scale).rounded(),
        "the height of the Export")
    },

    Scenario("Select, stack, copy and delete images on the Board") { user in
      let board = try await user.openBoardWithPlainImages(3)
      try check(!user.has("Delete", in: board), "nothing to delete yet")
      try check(await !user.control("Redo", in: board).isEnabled, "nothing to redo")

      // The keyboard alone reaches an image and moves it.
      await user.press(.right)
      try check(board.selectedImages, is: [0], "the image after an arrow key")
      await user.press(.right)
      try check(await user.colorsOnBoard(), is: [1, 0, 2], "the order after an arrow key")
      await user.press(.right, .option)
      try check(board.selectedImages, is: [2], "the image after ⌥ and an arrow key")
      await user.press(.escape)
      try check(board.selectedImages, is: [], "nothing selected after Escape")

      // ⇧ and a drag over the empty surface select several.
      let frames = board.imagesOnBoard.map(\.frame)
      await user.click(at: frames[0].center, in: board)
      user.modifiers = .shift
      await user.click(at: frames[1].center, in: board)
      user.modifiers = []
      try check(board.selectedImages, is: [0, 1], "the images after ⇧ and a click")
      await user.drag(
        from: CGPoint(x: frames[2].maxX + 20, y: frames[2].maxY + 20),
        to: frames[1].center, in: board)
      try check(board.selectedImages, is: [1, 2], "the images after a drag beside them")
      try await user.click("Delete", in: board)
      try check(await user.colorsOnBoard(), is: [1], "what is left")
      await user.pressCommand("z")

      // Only in Free is there an order from front to back.
      try check(!user.has("Bring to Front", in: board), "no order in a tidy layout")
      try await user.click("Free", in: board)
      // The second one from the left came first, so it lies below the others.
      await user.click(at: board.imagesOnBoard[1].frame.center, in: board)
      for (name, key) in [
        ("Bring to Front", "]"), ("Send to Back", "["), ("Delete", "⌫"), ("Undo", "⌘Z"),
      ] {
        let button = try await user.control(name, in: board)
        try check(button.role, is: "AXButton", "the role of \(name)")
        try check(button.help?.contains(key) == true, "the tooltip of \(name) has its key")
      }
      try check(await !user.control("Send to Back", in: board).isEnabled, "it is at the back")
      try await user.click("Bring to Front", in: board)
      try check(await !user.control("Bring to Front", in: board).isEnabled, "it is in front")
      try check(board.namelessControls, is: [], "the controls without a name")

      user.mac.menus.choice = "Duplicate"
      await user.click(at: board.imagesOnBoard[2].frame.center, in: board, button: .right)
      try check(board.imagesOnBoard.count, is: 4, "the images after Duplicate")
      try check(board.selectedImages.count, is: 1, "the copy is selected")
      await user.press(.delete)
      try check(board.imagesOnBoard.count, is: 3, "the images after Delete")
      await user.pressCommand("a")
      await user.pressCommand("d")
      try check(board.imagesOnBoard.count, is: 6, "the images after ⌘D for all")
      user.losesBoard = true
    },

    Scenario("Resize an image on the Board, and snap it to its neighbours") { user in
      let board = try await user.openBoardWithPlainImages(2)
      try await user.click("Free", in: board)
      let scale = user.mac.screen.scale
      // An image is 120 points wide on the Board, whatever the zoom.
      let zoom = board.imagesOnBoard[0].frame.width / 120

      // Four points are too few to leave the line of the other image, but not with ⌘.
      for (flags, wanted) in [([], 0), (.command, 4)] as [(NSEvent.ModifierFlags, CGFloat)] {
        let frame = board.imagesOnBoard[1].frame
        user.modifiers = flags
        await user.drag(
          from: frame.center, to: CGPoint(x: frame.midX + 60, y: frame.midY - 4), in: board)
        user.modifiers = []
        try check(
          CGFloat(try await user.copyOfBoard().height),
          is: ((48 + 100 + wanted / zoom + 48) * scale).rounded(), "the height of the Export")
        await user.pressCommand("z")
      }

      // A corner makes the selected image half as large. One step to undo brings it back.
      let before = try await user.copyOfBoard()
      let frame = board.imagesOnBoard[1].frame
      await user.click(at: frame.center, in: board)
      await user.drag(
        from: CGPoint(x: frame.maxX, y: frame.minY),
        to: CGPoint(x: frame.midX, y: frame.midY), in: board)
      try check(board.imagesOnBoard[1].frame.width, is: frame.width / 2, "the width on screen")
      try check(
        try await user.copyOfBoard().width, is: Int((48 + 120 + 24 + 60 + 48) * scale),
        "the width of the Export")
      await user.pressCommand("z")
      try check(try await user.copyOfBoard(), is: before, "the Export after undo")

      // The same without a pointer.
      user.mac.menus.choice = "Larger"
      await user.click(at: frame.center, in: board, button: .right)
      try check(
        try await user.copyOfBoard().width, is: Int((48 + 120 + 24 + 130 + 48) * scale),
        "the width of the Export after Larger")
    },

    Scenario("Hold an image at the edge of the Board, and it scrolls") { user in
      let board = try await user.openBoardWithPlainImages(2)
      try await user.click("Free", in: board)
      let canvas = try find(board.allViews.lazy.compactMap { $0 as? BoardCanvas }.first, "canvas")
      let start = canvas.board.viewport.transform.tx
      let frames = board.imagesOnBoard.map(\.frame)
      user.press(at: frames[1].center, in: board)
      user.move(to: CGPoint(x: board.frame.maxX - 4, y: frames[1].midY))
      // The pointer rests. The Board must go on without another event.
      try await user.wait(for: "the Board to scroll") {
        canvas.board.viewport.transform.tx < start - 200
      }
      user.release()
      await user.settle()
      let ended = board.imagesOnBoard.map(\.frame)
      try check(ended[1].midX - ended[0].midX > board.frame.width / 2, "the image went along")
      await user.settle()
      try check(board.imagesOnBoard.map(\.frame), is: ended, "the places after the drag")
      user.losesBoard = true
    },

    Scenario("A click that brings the Board to the front moves nothing") { user in
      let board = try await user.openBoardWithPlainImages(3)
      await user.clickAnotherApp()
      let frames = board.imagesOnBoard.map(\.frame)
      await user.drag(from: frames[0].center, to: frames[2].center, in: board)
      try check(board.isKeyWindow, "the Board has the keyboard")
      try check(board.imagesOnBoard.map(\.frame), is: frames, "the places")
      try check(board.selectedImages, is: [], "the selection")
      await user.drag(
        from: frames[0].center, to: CGPoint(x: frames[2].maxX - 10, y: frames[2].midY), in: board)
      try check(await user.colorsOnBoard(), is: [1, 2, 0], "the order after the next drag")
    },

    Scenario("Images move to their places, but not with Reduce Motion") { user in
      let board = try await user.openBoardWithPlainImages(3)
      for isReduced in [false, true] {
        let answer: @convention(block) (AnyObject) -> Bool = { _ in isReduced }
        MethodReplacement.replace(
          "accessibilityDisplayShouldReduceMotion", of: NSWorkspace.self, with: answer)
        try await user.click(isReduced ? "Grid" : "Column", in: board)
        let flights = board.flightsOnBoard
        if isReduced {
          try check(flights, is: 0, "the images that move")
        } else {
          try check(flights > 0, "the images move")
        }
        // A click counts at once, where the images will be.
        await user.click(at: board.imagesOnBoard[2].frame.center, in: board)
        try check(board.selectedImages, is: [2], "the image under a click during the movement")
      }
      user.losesBoard = true
    },

    Scenario("Images at rest on the Board stay at rest") { user in
      let scale = user.mac.screen.scale
      let sizes = [(147, 232), (148, 219), (139, 207), (122, 227), (347, 232), (209, 233)]
      for (index, size) in sizes.enumerated() {
        let picture = Picture.plain(
          0x203040, width: Int(CGFloat(size.0) * scale), height: Int(CGFloat(size.1) * scale))
        try user.writeImage(picture, as: "\(index).png", pixelsPerPoint: scale)
      }
      let board = try await user.openBoard()
      try await user.addToBoard(sizes.indices.map { "\($0).png" }, in: board, count: sizes.count)
      for layout in ["Row", "Two Rows", "Grid"] {
        try await user.click(layout, in: board)
        let starts = board.startsOfFlights
        try check(!starts.isEmpty, "the images move to \(layout)")
        await user.click(at: board.imagesOnBoard[0].frame.center, in: board)
        try check(
          board.startsOfFlights.subtracting(starts), is: [],
          "the movements that a click starts in \(layout)")
      }
      user.losesBoard = true
    },

    Scenario("The first image after an empty Board has its own size") { user in
      let board = try await user.openBoard()
      let scale = user.mac.screen.scale
      let (large, small) = (CGSize(width: 2000, height: 1500), CGSize(width: 120, height: 100))
      for (name, size) in [("large.png", large), ("small.png", small)] {
        let picture = Picture.plain(
          0x203040, width: Int(size.width * scale), height: Int(size.height * scale))
        try user.writeImage(picture, as: name, pixelsPerPoint: scale)
      }
      try await user.addToBoard(["large.png", "large.png"], in: board, count: 2)
      await user.pressCommand("a")
      await user.press(.delete)
      try await user.addToBoard(["small.png"], in: board, count: 1)
      try check(board.imagesOnBoard[0].frame.size, is: small, "the size on screen")
      user.losesBoard = true
    },

    Scenario("Add to a Board that was emptied, however long the first images took") { user in
      let board = try await user.openBoard()
      try user.writeImage(
        user.mac.screen.picture(at: ExampleScreen.button), as: "button.png",
        pixelsPerPoint: user.mac.screen.scale)
      // Each time is on another side of the moment at which the button starts to show its spinner.
      for time in [0, 150, 190, 200, 210, 250, 400] {
        user.mac.imageFiles.readingTime = .milliseconds(time)
        try await user.addToBoard(["button.png"], in: board, count: 1)
        // Longer than the button waits before it shows the spinner.
        try await Task.sleep(for: .milliseconds(300))
        await user.pressCommand("a")
        await user.press(.delete)
        await user.settle()
        try check(
          board.controls.contains { $0.name == "Add Images…" },
          "the button still works after \(time) ms")
      }
    },

    Scenario("Pictures of arranging the Board", showing: .light) { user in
      let scale = user.mac.screen.scale
      for (name, area) in [
        ("button.png", ExampleScreen.button),
        ("part.png", CGRect(x: 460, y: 240, width: 480, height: 280)),
        ("page.png", ExampleScreen.light.page),
      ] {
        try user.writeImage(user.mac.screen.picture(at: area), as: name, pixelsPerPoint: scale)
      }
      let board = try await user.openBoard()
      try await user.addToBoard(
        ["part.png", "page.png", "part.png", "button.png"], in: board, count: 4)
      await user.click(at: board.imagesOnBoard[0].frame.center, in: board)
      user.movePointer(to: board.imagesOnBoard[1].frame.center, in: board)
      await user.settle()
      try await user.checkPicture(of: board, as: "board/selected")

      user.press(at: board.imagesOnBoard[0].frame.center, in: board)
      let last = board.imagesOnBoard[2].frame
      user.move(to: CGPoint(x: last.midX + 30, y: last.midY + 20))
      await user.settle()
      try await user.checkPicture(of: board, as: "board/dragging")
      user.release()
      await user.settle()

      try await user.click("Free", in: board)
      let frames = board.imagesOnBoard.map(\.frame)
      await user.drag(
        from: frames[1].center, to: CGPoint(x: frames[1].midX - 90, y: frames[1].midY - 60),
        in: board)
      await user.pressCommand("a")
      user.movePointer(to: CGPoint(x: 860, y: 1100), in: board)
      try await user.checkPicture(of: board, as: "board/several-selected")

      let corner = board.imagesOnBoard.map(\.frame).reduce(CGRect.null) { $0.union($1) }
      user.press(at: CGPoint(x: corner.minX - 20, y: corner.maxY + 15), in: board)
      user.move(to: CGPoint(x: corner.minX + 160, y: corner.maxY - 90))
      await user.settle()
      try await user.checkPicture(of: board, as: "board/area")
      user.release()
      user.losesBoard = true
    },

    Scenario("Pictures of resizing and snapping on the Board", showing: .light) { user in
      let board = try await user.openBoardWithPlainImages(3)
      try await user.click("Free", in: board)
      let frames = board.imagesOnBoard.map(\.frame)
      await user.drag(
        from: frames[2].center, to: CGPoint(x: frames[2].midX, y: frames[2].midY - 200), in: board)

      // As far from the second image as that is from the first, and on one line with both.
      // The drop fitted the page again, so everything has a new place in the window.
      let now = board.imagesOnBoard.map(\.frame)
      let moved = now[2]
      user.press(at: moved.center, in: board)
      user.move(to: CGPoint(x: 2 * now[1].midX - now[0].midX + 3, y: now[1].midY + 3))
      await user.settle()
      try await user.checkPicture(of: board, as: "board/snapping")
      user.move(to: CGPoint(x: moved.midX - 40, y: moved.midY))
      user.release()
      await user.settle()

      // Smaller, and then nearly as wide as the others.
      let frame = board.imagesOnBoard[2].frame
      let corner = CGPoint(x: frame.maxX, y: frame.minY)
      await user.drag(from: corner, to: CGPoint(x: corner.x - 40, y: corner.y + 33), in: board)
      let small = board.imagesOnBoard[2].frame
      user.press(at: CGPoint(x: small.maxX, y: small.minY), in: board)
      let other = board.imagesOnBoard[0].frame
      user.move(
        to: CGPoint(x: small.minX + other.width + 3, y: small.maxY - other.height - 3))
      await user.settle()
      try await user.checkPicture(of: board, as: "board/resizing")
      user.release()
      user.losesBoard = true
    },

    Scenario("Measure dragging 20 Retina images on the Board", onlyByName: true) { user in
      let board = try await user.openBoard()
      let names = (1...20).map { "\($0).png" }
      guard let picture = Picture.ofPlaces(width: 2880, height: 1800) else {
        throw Failure("there is no image")
      }
      for name in names { try user.writeImage(picture, as: name, pixelsPerPoint: 2) }
      try await user.addToBoard(names, in: board, count: 20)
      let canvas = try find(board.allViews.lazy.compactMap { $0 as? BoardCanvas }.first, "canvas")
      var report: [String] = []
      for layout in ["Grid", "Free"] {
        try await user.click(layout, in: board)
        try await Task.sleep(for: .milliseconds(400))
        for selectsAll in [false, true] {
          await user.press(.escape)
          if selectsAll { await user.pressCommand("a") }
          let meter = FrameMeter(canvas)
          let times = try await meter.drag(from: board.imagesOnBoard[7].frame.center, in: board)
          report.append("\(layout), \(selectsAll ? "20 images" : "1 image"): \(times)")
        }
      }
      report.append("Memory: \(Computing.megabytes) MB")
      Evidence.save(report.joined(separator: "\n"), as: "measures")
      user.losesBoard = true
    },
  ]
}

extension CGRect {
  var center: CGPoint { CGPoint(x: midX, y: midY) }
}

extension NSWindow {
  /// How many images lie in each row, from top to bottom.
  fileprivate var rowsOfImages: [Int] {
    Dictionary(grouping: imagesOnBoard) { $0.frame.maxY.rounded() }
      .sorted { $0.key > $1.key }.map(\.value.count)
  }

  /// Which images VoiceOver calls selected, counted from 0 in reading order.
  fileprivate var selectedImages: [Int] {
    imagesOnBoard.enumerated().filter { $0.element.isSelected }.map(\.offset)
  }

  /// How many images are on their way to a new place.
  fileprivate var flightsOnBoard: Int { flights.count }

  /// When each movement on the Board began.
  fileprivate var startsOfFlights: Set<CFTimeInterval> { Set(flights.map(\.beginTime)) }

  private var flights: [CAAnimation] {
    @MainActor func find(in layer: CALayer) -> [CAAnimation] {
      [layer.animation(forKey: "flight")].compactMap(\.self)
        + (layer.sublayers ?? []).flatMap { find(in: $0) }
    }
    let canvas = allViews.lazy.compactMap { $0 as? BoardCanvas }.first
    return canvas?.layer.map { find(in: $0) } ?? []
  }
}

extension User {
  /// The colours of `openBoardWithPlainImages`, in this order.
  private static let colors = [0x203040, 0x702020, 0x207020, 0x202070]

  /// Opens the Board with `count` images of 120 × 100 points, each with one colour.
  func openBoardWithPlainImages(_ count: Int) async throws -> NSWindow {
    let scale = mac.screen.scale
    var names: [String] = []
    for (index, color) in Self.colors.prefix(count).enumerated() {
      let picture = Picture.plain(
        color, width: Int(120 * scale), height: Int(100 * scale))
      names.append("\(index).png")
      try writeImage(picture, as: "\(index).png", pixelsPerPoint: scale)
    }
    let board = try await openBoard()
    try await addToBoard(names, in: board, count: count)
    return board
  }

  /// Copies the Board, and takes the image from the clipboard.
  func copyOfBoard() async throws -> Picture {
    let before = mac.clipboard.pasteboard.changeCount
    await pressCommand("c")
    try await wait(for: "the copy") { mac.clipboard.pasteboard.changeCount != before }
    return try await copiedPicture()
  }

  /// The numbers of the images in the Export, from left to right in rows.
  fileprivate func colorsOnBoard() async throws -> [Int] {
    let picture = try await copyOfBoard()
    return Self.colors.indices.compactMap { index in
      picture.firstPlace(of: Self.colors[index]).map { (index, $0) }
    }
    .sorted { ($0.1.y, $0.1.x) < ($1.1.y, $1.1.x) }.map(\.0)
  }

  /// Whether there is a control called `name` now.
  fileprivate func has(_ name: String, in window: NSWindow) -> Bool {
    window.controls.contains { $0.isCalled(name) }
  }
}
