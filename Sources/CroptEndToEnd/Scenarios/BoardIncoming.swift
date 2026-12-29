import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// Images that the user drops or pastes on the Board.
  static let boardIncoming = [
    Scenario("Drop files from Finder on the Board") { user in
      let first = try picture(200, 160)
      // As high as the first one, or the rows of the Board would make one of them smaller.
      let second = try picture(120, 160)
      try user.writeImage(first, as: "z.png", pixelsPerPoint: 1)
      try user.writeImage(second, as: "a.png", pixelsPerPoint: 1)
      try Data("no image".utf8).write(
        to: user.mac.imageFiles.folder.appending(component: "notes.txt"))
      let board = try await user.openBoard()

      // Nothing here is an image, so the Board refuses it, and a drop does nothing.
      let text = TestDrag(user.files("notes.txt"))
      try check(!(await user.hold(text, over: board)), "the Board refuses a text file")
      text.drop()
      let link = TestDrag([try web("https://example.com/image.png")])
      try check(!(await user.hold(link, over: board)), "the Board refuses a link")
      link.drop()
      await user.settle()
      try check(board.imagesOnBoard.count, is: 0, "the images on the Board")

      try await user.drop(TestDrag(user.files("z.png", "a.png")), on: board)
      try await user.waitForImages(2, on: board)
      await user.pressCommand("c")
      let copy = try await user.copiedPicture()
      try check(copy.width, is: 48 + 200 + 24 + 120 + 48, "the width")
      let inside = CGRect(x: 12, y: 12, width: 96, height: 136)
      try check(
        copy.cropped(to: inside.offsetBy(dx: 48, dy: 48)), is: first.cropped(to: inside),
        "the first image")
      try check(
        copy.cropped(to: inside.offsetBy(dx: 48 + 200 + 24, dy: 48)),
        is: second.cropped(to: inside), "the second image")

      // The others arrive, and one message names the file that is no image.
      try await user.drop(TestDrag(user.files("notes.txt", "a.png")), on: board)
      try await user.answer("Cropt could not add “notes.txt”", .no)
      try await user.waitForImages(3, on: board)
      user.losesBoard = true
    },

    Scenario("Drop images from another app on the Board") { user in
      let scale = user.mac.screen.scale
      let image = try picture(Int(200 * scale), Int(160 * scale))
      let data = try user.imageFile(image, pixelsPerPoint: scale)
      let board = try await user.openBoard()

      // The app has the image in memory, and gives it only at the drop.
      let lazy = LazyImage(data)
      let drag = TestDrag([lazy.item()])
      try check(await user.hold(drag, over: board), "the Board takes the image")
      try check(lazy.timesRead, is: 0, "the reads before the drop")
      drag.drop()
      try await user.waitForImages(1, on: board)
      try check(
        board.imagesOnBoard.first?.frame.size, is: CGSize(width: 200, height: 160),
        "the size on screen")

      // The app writes a file only when it is dropped, and Cropt deletes it again.
      user.mac.promises.files["public.png"] = ("photo.png", data)
      let promise = NSFilePromiseProvider(fileType: "public.png", delegate: promisingApp)
      try await user.drop(TestDrag([promise]), on: board)
      try await user.waitForImages(2, on: board)
      try check(user.mac.promises.folders.count, is: 1, "the folders for another app")
      try check(user.mac.temporaryFiles.count, is: 0, "the number of temporary files")
      let folder = user.mac.promises.folders.first?.path(percentEncoded: false) ?? ""
      try check(
        folder.hasPrefix(user.mac.temporaryFolder.path(percentEncoded: false)), "it is ours")
      try check(!FileManager.default.fileExists(atPath: folder), "the folder is gone")

      user.mac.promises.files = [:]
      let broken = NSFilePromiseProvider(fileType: "public.png", delegate: promisingApp)
      try await user.drop(TestDrag([broken]), on: board)
      try await user.answer("Cropt could not add the image", .no)

      let movie = NSFilePromiseProvider(fileType: "public.mpeg-4", delegate: promisingApp)
      let refused = TestDrag([movie])
      try check(!(await user.hold(refused, over: board)), "the Board refuses a film")
      refused.leave()
      user.losesBoard = true
    },

    Scenario("Drag a Thumbnail and the image of an Editor to the Board") { user in
      // Dropped as files, they would be small JPGs. And in another app, they would close.
      try user.mac.settings.set(.imageFormat, to: .jpg)
      try user.mac.settings.set(.scalesTo1x, to: true)
      user.capturesToLose = 1
      let scale = Int(user.mac.screen.scale)
      let picture = try await user.captureArea(CGRect(x: 100, y: 100, width: 200, height: 160))
      let board = try await user.openBoard()
      user.mac.drops.window = board
      try await user.dragOut("Capture", of: user.thumbnail())
      try await user.waitForImages(1, on: board)
      let editor = try await user.edit()
      try await editor.choose("Redaction")
      try await editor.drag(from: .zero, to: CGPoint(x: 200 * scale, y: 160 * scale))
      try await user.dragOut("Edited image", of: editor.window)
      try await user.waitForImages(2, on: board)

      try check(
        board.imagesOnBoard.map(\.frame.size),
        is: [CGSize(width: 200, height: 160), CGSize(width: 200, height: 160)],
        "the sizes on screen")
      try await user.wait(for: "the Thumbnail") { user.thumbnails.count == 1 }
      try check(user.windows.allSatisfy { $0.title != "Receipt" }, "there is no Receipt")
      try check(user.mac.drops.files.count, is: 0, "the number of files another app took")

      try user.mac.settings.set(.imageFormat, to: .png)
      try user.mac.settings.set(.scalesTo1x, to: false)
      try check(board.isKeyWindow, "the Board has the keyboard after a drop")
      await user.pressCommand("s")
      let saved = try await user.savedPicture()
      let inside = CGRect(x: 12, y: 12, width: 176, height: 136)
        .applying(CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale)))
      func part(from left: Int) -> Picture {
        saved.cropped(to: inside.offsetBy(dx: CGFloat(left * scale), dy: CGFloat(48 * scale)))
      }
      try check(part(from: 48), is: picture.cropped(to: inside), "the Thumbnail on the Board")
      try check(
        part(from: 48 + 200 + 24).difference(from: picture.cropped(to: inside)) != nil,
        "the Redaction is on the Board")
    },

    Scenario("The Board does not take its own image, nor a drag that may not copy") { user in
      try user.writeImage(try picture(200, 160), as: "one.png", pixelsPerPoint: 1)
      let board = try await user.openBoard()
      let own = TestDrag(user.files("one.png"), from: board.contentView)
      try check(!(await user.hold(own, over: board)), "the Board refuses what comes from itself")
      own.drop()
      let moved = TestDrag(user.files("one.png"), allowing: .move)
      try check(!(await user.hold(moved, over: board)), "the Board refuses to move a file")
      moved.drop()
      await user.settle()
      try await user.waitUntilBackgroundRests()
      try check(board.imagesOnBoard.count, is: 0, "the images on the Board")
    },

    Scenario("Paste images on the Board") { user in
      let first = try picture(200, 160)
      let lazy = LazyImage(try user.imageFile(first, pixelsPerPoint: 1))
      user.copyInAnotherApp([lazy.item()])
      let board = try await user.openBoard()
      user.leaveBoard(board)
      await user.settle()
      try check(lazy.timesRead, is: 0, "the reads before the user pastes")

      await user.pressCommand("v")
      try await user.waitForImages(1, on: board)
      try check(lazy.timesRead, is: 1, "the reads after the user pasted")

      // Finder copies a file together with a picture of its icon.
      try user.writeImage(try picture(120, 160), as: "two.png", pixelsPerPoint: 1)
      user.copyInAnotherApp(user.files("two.png"))
      user.mac.clipboard.pasteboard.addTypes([.tiff], owner: nil)
      user.mac.clipboard.pasteboard.setData(Data("an icon".utf8), forType: .tiff)
      await user.pressCommand("v")
      try await user.waitForImages(2, on: board)
      await user.pressCommand("c")
      try check(
        try await user.copiedPicture().width, is: 48 + 200 + 24 + 120 + 48, "the width")

      user.copyInAnotherApp(["only text" as NSString])
      await user.pressCommand("v")
      try await user.answer("There is no image to paste", .no)
      try check(board.imagesOnBoard.count, is: 2, "the images on the Board")
    },

    Scenario("Pictures of a drop on the Board", showing: .light) { user in
      let scale = user.mac.screen.scale
      try user.writeImage(
        user.mac.screen.picture(at: CGRect(x: 460, y: 240, width: 480, height: 280)),
        as: "part.png", pixelsPerPoint: scale)
      let board = try await user.openBoard()
      user.leaveBoard(board)
      let drag = TestDrag(user.files("part.png"))
      try check(await user.hold(drag, over: board), "the Board takes the file")
      try await user.checkPicture(of: board, as: "board/empty-drop")
      drag.drop()
      try await user.waitForImages(1, on: board)
      let next = TestDrag(user.files("part.png"))
      try check(await user.hold(next, over: board), "the Board takes the file")
      try await user.checkPicture(of: board, as: "board/drop")
      let held = user.drawing(of: board)
      next.leave()
      await user.settle()
      let left = user.drawing(of: board)
      try check(
        held.flatMap { left?.difference(from: $0) } != nil, "the line goes when the drag leaves")
      user.losesBoard = true
    },
  ]

  /// Stands for the app that promised a file. `TestPromises` writes it.
  @MainActor private static let promisingApp = PromisingApp()

  private static func picture(_ width: Int, _ height: Int) throws -> Picture {
    guard let picture = Picture.ofPlaces(width: width, height: height) else {
      throw Failure("there is no image")
    }
    return picture
  }

  private static func web(_ address: String) throws -> NSURL {
    guard let url = NSURL(string: address) else { throw Failure("\(address) is no address") }
    return url
  }
}

private final class PromisingApp: NSObject, NSFilePromiseProviderDelegate {
  func filePromiseProvider(
    _ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String
  ) -> String { "photo.png" }

  func filePromiseProvider(
    _ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
    completionHandler: @escaping ((any Error)?) -> Void
  ) { completionHandler(CocoaError(.fileWriteUnknown)) }
}

extension User {
  fileprivate func waitForImages(
    _ count: Int, on board: NSWindow, file: String = #fileID, line: Int = #line
  ) async throws {
    try await wait(for: "\(count) images on the Board", file: file, line: line) {
      board.imagesOnBoard.count == count
    }
  }
}
