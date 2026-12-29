import AppKit

extension Scenario {
  /// The Board as one image is dragged out, its window closes, and Cropt quits.
  static let boardLeaving = [
    Scenario("Drag the Board into another app, close it and quit") { user in
      try user.mac.settings.set(.closesAfterExport, to: true)
      _ = try await user.captureArea()
      let scale = user.mac.screen.scale
      // Large, so making the image takes a while.
      guard let picture = Picture.ofPlaces(width: 1600, height: 1200) else {
        throw Failure("there is no image")
      }
      try user.writeImage(picture, as: "first.png", pixelsPerPoint: scale)
      let board = try await user.openBoard()
      await user.pressCommand("w")
      try check(!board.isVisible, "an empty Board closes")
      _ = try await user.openBoard()
      try await user.addToBoard(["first.png"], in: board, count: 1)
      let handle = "Board as one image"
      let control = try await user.control(handle, in: board)
      try check(control.role, is: "AXImage", "the role of the handle")
      try check(control.help, is: "Drag the image into another app", "the tooltip of the handle")
      try check(board.namelessControls, is: [], "the controls without a name")

      // An app that does not take it leaves nothing on the disk, and the Board is not kept.
      user.mac.drops.areAccepted = false
      try await user.dragOut(handle, of: board)
      try check(user.mac.temporaryFiles.count, is: 0, "the number of temporary files")
      await user.pressCommand("w")
      try check(!board.isVisible, "the Board closes without a question")
      let question = "Quit and lose 1 capture and the Board?"
      try await user.chooseFromMenuBar("Quit Cropt")
      try await user.answer(question, .no)
      try check(!user.hasQuit, "Cropt is still running")

      _ = try await user.openBoard()
      try check(board.imagesOnBoard.count, is: 1, "the number of images after opening it again")
      user.mac.drops.areAccepted = true
      try await user.dragOut(handle, of: board)
      try check(user.mac.temporaryFiles.count, is: 1, "the number of temporary files")
      try check(board.isVisible, "the Board stays open")
      guard let dropped = user.mac.drops.pictures.last else { throw Failure("nothing was dropped") }
      try await user.click("Save", in: board)
      try check(await user.savedPicture(), is: dropped, "the saved file, like the dropped one,")
      try check(board.isVisible, "the Board stays open after saving")

      // The Board is kept now, and the Capture is not.
      try await user.chooseFromMenuBar("Quit Cropt")
      try await user.answer("Quit and lose 1 capture?", .no)
      try await user.addToBoard(["first.png"], in: board, count: 2)
      user.capturesToLose = 1
      user.losesBoard = true
    },

    Scenario("Dragging the Board out starts at once") { user in
      try user.mac.settings.set(.imageFormat, to: .jpg)
      guard let picture = Picture.ofPlaces(width: 2000, height: 1400) else {
        throw Failure("there is no image")
      }
      try user.writeImage(picture, as: "large.png", pixelsPerPoint: 1)
      let board = try await user.openBoard()
      try await user.addToBoard(["large.png"], in: board, count: 1)
      try await user.hover(over: "Board as one image", in: board)
      try await user.checkThatDragStartsAtOnce("Board as one image", of: board, showing: picture)
    },
  ]
}
