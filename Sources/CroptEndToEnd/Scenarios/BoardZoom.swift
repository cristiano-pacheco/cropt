import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// Zooming and panning on the Board.
  static let boardZoom = [
    glide(isReduced: false), glide(isReduced: true),
    Scenario("Zoom and pan the Board, and the copy stays the same") { user in
      let board = try await user.boardWithTwoImages()
      await user.pressCommand("c")
      let before = try await user.copiedPicture()
      let fitted = try user.placeOfFirstImage(on: board)
      try await user.checkZoom(of: board, is: "100%")

      // Every way to zoom keeps the place under the pointer. Here that is a corner of the image.
      let corner = CGPoint(x: fitted.minX, y: fitted.maxY)
      await user.pinch(by: 1, at: corner, in: board)
      try await user.checkZoom(of: board, is: "200%")
      try user.checkCorner(of: board, is: corner, width: fitted.width * 2)
      await user.zoomWithWheel(lines: -5, at: corner, in: board)
      try await user.checkZoom(of: board, is: "121%")
      try user.checkCorner(of: board, is: corner, width: nil)
      await user.scroll(by: CGVector(dx: 0, dy: 60), at: corner, in: board, .command)
      try await user.checkZoom(of: board, is: "164%")
      try user.checkCorner(of: board, is: corner, width: nil)

      try await user.click("Zoom", in: board)
      try await user.click("400%", in: board)
      try await user.checkZoom(of: board, is: "400%")
      await user.pressCommand("-")
      try await user.checkZoom(of: board, is: "300%")
      await user.pressCommand("=")
      try await user.checkZoom(of: board, is: "400%")
      await user.pressCommand("0")
      try await user.checkZoom(of: board, is: "100%")
      try check(user.placeOfFirstImage(on: board).size, is: fitted.size, "the size at 100%")

      // Two fingers, Space and a drag, and the middle button.
      await user.pressCommand("9")
      try check(user.placeOfFirstImage(on: board), is: fitted, "the place after Fit")
      await user.scroll(by: CGVector(dx: 30, dy: 20), at: corner, in: board)
      let scrolled = fitted.offsetBy(dx: 30, dy: -20)
      try check(user.placeOfFirstImage(on: board), is: scrolled, "the place after two fingers")
      await user.hold(" ")
      await user.drag(from: corner, to: CGPoint(x: corner.x - 50, y: corner.y + 10), in: board)
      await user.letGo(" ")
      let dragged = scrolled.offsetBy(dx: -50, dy: 10)
      try check(user.placeOfFirstImage(on: board), is: dragged, "the place after Space")
      await user.drag(from: corner, to: CGPoint(x: corner.x + 20, y: corner.y), in: board)
      try check(user.placeOfFirstImage(on: board), is: dragged, "a plain drag does not pan")
      await user.drag(
        from: corner, to: CGPoint(x: corner.x + 8, y: corner.y + 40), in: board, button: .middle)
      try check(
        user.placeOfFirstImage(on: board), is: dragged.offsetBy(dx: 8, dy: 40),
        "the place after the middle button")

      try await user.click("Zoom", in: board)
      try await user.click("Fit in Window", in: board)
      try check(user.placeOfFirstImage(on: board), is: fitted, "the place after Fit")

      await user.pressCommand("c")
      try check(try await user.copiedPicture(), is: before, "the copy")
    },

    Scenario("A double tap shows one image of the Board, and then all") { user in
      let board = try await user.boardWithTwoImages(width: 1200, height: 900)
      let fitted = try user.placeOfFirstImage(on: board)
      let middle = CGPoint(x: fitted.midX, y: fitted.midY)
      await user.doubleTap(at: middle, in: board)
      let near = try user.placeOfFirstImage(on: board)
      try check(near.width > fitted.width, "the image is larger")
      try check(board.frame.contains(near), "all of the image is in the window")
      await user.doubleTap(at: middle, in: board)
      try check(user.placeOfFirstImage(on: board), is: fitted, "the place after the second one")
      user.losesBoard = true
    },

    Scenario("Space let go in another window does not stay down on the Board") { user in
      let board = try await user.boardWithTwoImages()
      await user.hold(" ")
      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.find("the settings") {
        user.windows.first { $0 !== board && $0.isKeyWindow }
      }
      await user.letGo(" ")
      settings.close()
      try await user.wait(for: "the Board") { board.isKeyWindow }

      let before = try user.placeOfFirstImage(on: board)
      let start = CGPoint(x: before.midX, y: before.midY)
      await user.drag(from: start, to: CGPoint(x: start.x + 30, y: start.y), in: board)
      try check(user.placeOfFirstImage(on: board), is: before, "a plain drag does not pan")
      user.losesBoard = true
    },

    Scenario("The Board opens fitted, and moves only when the user asks") { user in
      let board = try await user.boardWithTwoImages(width: 1200, height: 900)
      let fitted = try user.placeOfFirstImage(on: board)
      await user.pressCommand("0")
      let near = try user.placeOfFirstImage(on: board)
      try check(near.size, is: CGSize(width: 1200, height: 900), "the size at 100%")
      // Neither a copy nor another window moves it.
      await user.pressCommand("c")
      try await user.chooseFromMenuBar("Settings…")
      await user.pressCommand("w")
      _ = try await user.openBoard()
      try check(user.placeOfFirstImage(on: board), is: near, "the place after other work")

      await user.pressCommand("w")
      let again = try await user.openBoard()
      try check(user.placeOfFirstImage(on: again), is: fitted, "the place after opening it again")
    },

    Scenario("Pictures of the Board at other sizes", showing: .light) { user in
      let scale = user.mac.screen.scale
      let board = try await user.openBoard()
      for (name, area) in [
        ("part.png", CGRect(x: 460, y: 240, width: 480, height: 280)),
        ("page.png", ExampleScreen.light.page),
      ] {
        try user.writeImage(user.mac.screen.picture(at: area), as: name, pixelsPerPoint: scale)
      }
      try await user.addToBoard(["part.png", "page.png"], in: board, count: 2)
      let bottom = CGRect(
        x: board.frame.minX, y: board.frame.minY, width: 420, height: 320)
      try await user.click("Zoom", in: board)
      try await user.checkPicture(of: board, as: "board/zoom", part: bottom)
      try await user.click("200%", in: board)
      user.movePointer(to: CGPoint(x: 860, y: 1100), in: board)
      try await user.checkPicture(of: board, as: "board/enlarged")
      user.losesBoard = true
    },
  ]

  private static func glide(isReduced: Bool) -> Scenario {
    let name =
      isReduced
      ? "With Reduce Motion the Board changes its zoom at once"
      : "The Board glides to the zoom of a key, but follows the fingers at once"
    return Scenario(name) { user in
      let answer: @convention(block) (AnyObject) -> Bool = { _ in isReduced }
      MethodReplacement.replace(
        "accessibilityDisplayShouldReduceMotion", of: NSWorkspace.self, with: answer)
      let board = try await user.boardWithTwoImages()
      let canvas = board.allViews.lazy.compactMap { $0 as? BoardCanvas }.first
      guard let layer = canvas?.layer else { throw Failure("there is no Board") }

      await user.pressCommand("=")
      try check(layer.isGliding, is: !isReduced, "whether the Board glides")
      try await user.checkZoom(of: board, is: "150%")
      let middle = CGPoint(x: board.frame.midX, y: board.frame.midY)
      await user.pinch(by: 0.1, at: middle, in: board)
      try check(!layer.isGliding, "the Board follows the fingers")
      user.losesBoard = true
    }
  }
}

extension CALayer {
  /// Whether it or something in it is on its way to another zoom.
  fileprivate var isGliding: Bool {
    animation(forKey: "glide") != nil || (sublayers ?? []).contains(where: \.isGliding)
  }
}

extension User {
  /// Opens the Board with two images of `width` × `height` points.
  fileprivate func boardWithTwoImages(
    width: Int = 200, height: Int = 160
  ) async throws -> NSWindow {
    let scale = Int(mac.screen.scale)
    guard let picture = Picture.ofPlaces(width: width * scale, height: height * scale) else {
      throw Failure("there is no image")
    }
    for name in ["first.png", "second.png"] {
      try writeImage(picture, as: name, pixelsPerPoint: mac.screen.scale)
    }
    let board = try await openBoard()
    try await addToBoard(["first.png", "second.png"], in: board, count: 2)
    return board
  }

  /// Where VoiceOver finds the first image, on the screen.
  fileprivate func placeOfFirstImage(on board: NSWindow) throws -> CGRect {
    guard let image = board.imagesOnBoard.first else {
      throw Failure("there is no image on the Board")
    }
    return image.frame
  }

  fileprivate func checkZoom(
    of board: NSWindow, is wanted: String, file: String = #fileID, line: Int = #line
  ) async throws {
    let zoom = try await control("Zoom", in: board, file: file, line: line)
    try check(zoom.value as? String, is: wanted, "the zoom", file: file, line: line)
  }

  /// Checks the top left corner of the first image. A place is on a whole pixel, so it may be half
  /// of one away.
  fileprivate func checkCorner(
    of board: NSWindow, is wanted: CGPoint, width: CGFloat?, file: String = #fileID,
    line: Int = #line
  ) throws {
    let place = try placeOfFirstImage(on: board)
    let distance = max(abs(place.minX - wanted.x), abs(place.maxY - wanted.y))
    try check(
      distance <= 0.51, "the corner stays under the pointer: \(place), \(wanted)", file: file,
      line: line)
    if let width { try check(place.width, is: width, "the width", file: file, line: line) }
  }
}
