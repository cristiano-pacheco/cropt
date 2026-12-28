import CoreGraphics

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// What happens to a Capture after the user is done with it, and how it comes back.
  static let closing = [
    Scenario("Copy closes the Thumbnail, and the Receipt brings it back") { user in
      let picture = try await user.captureArea()
      try await user.click("Copy", in: user.thumbnail())
      let receipt = try await user.receipt()
      _ = try await user.control("Copied", in: receipt)
      try check(user.thumbnails.isEmpty, "the Thumbnail is gone")
      try check(user.mac.clipboard.picture, is: picture, "the copied image")
      user.keepPicture(of: receipt, as: "receipt")

      try await user.click("Bring Back", in: receipt)
      let thumbnail = try await user.thumbnail()
      try await user.click("Close", in: thumbnail)
      _ = try await user.control("Undo", in: user.receipt())
      try await user.hover(over: "Closed", in: user.receipt())
      try await user.letTimePass(.seconds(10))
      _ = try await user.receipt()
      try await user.click("Undo", in: user.receipt())
      _ = try await user.thumbnail()
    },

    Scenario("A Receipt that appears under the pointer stays until the pointer leaves") { user in
      user.capturesToLose = 1
      // Then Close and the Receipt are in the same place.
      try user.mac.settings.set(.quickAccessCorner, to: .topRight)
      _ = try await user.captureArea()
      _ = try await user.captureArea()
      try await user.click("Close", in: user.thumbnails[0])
      let receipt = try await user.receipt()
      try check(receipt.frame.contains(QuietMac.pointer), "the pointer is on the Receipt")
      // It looks when it stands still, in real time, and not in that of the clock below.
      try await user.wait(for: "the Receipt to notice the pointer") {
        (receipt.contentView as? any PointerFollowing)?.isUnderPointer == true
      }
      try await user.letTimePass(.seconds(30))
      _ = try await user.receipt()

      try await user.hover(over: "Capture", in: user.thumbnail())
      try await user.letTimePass(.seconds(6))
      try await user.wait(for: "the Receipt to leave") { !receipt.isVisible }
    },

    Scenario("Edit a Capture while its save has not ended") { user in
      let picture = try await user.captureArea()
      user.mac.folder.keepsPanelOpen = true
      try await user.click("Save", in: user.thumbnail())
      try await user.wait(for: "the panel for the folder") { user.mac.folder.isPanelOpen }
      let editor = try await user.edit()
      user.mac.folder.closePanel()
      try check(await user.savedPicture(), is: picture, "the saved file")
      _ = try await user.control("Saved", in: editor.window)

      try await editor.choose("Rectangle")
      try await editor.drag(from: CGPoint(x: 50, y: 60), to: CGPoint(x: 250, y: 160))
      try await user.click("Copy", in: editor)
      let rectangle = RectangleAnnotation(
        box: CGRect(x: 50, y: 60, width: 200, height: 100),
        style: user.style(of: RectangleAnnotation.self, on: picture))
      try check(
        await user.copiedPicture(), is: try await picture.with([rectangle]), "the copied image")
      try await user.wait(for: "the Editor to close") { user.editorWindows.isEmpty }
    },

    Scenario("Close a Thumbnail with an open Editor, and undo: no edit is lost") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Rectangle")
      try await editor.drag(from: CGPoint(x: 50, y: 60), to: CGPoint(x: 250, y: 160))
      await user.clickAnotherApp()
      try await user.click("Close", in: user.thumbnail())
      try await user.wait(for: "the Editor to close") { user.editorWindows.isEmpty }

      try await user.click("Undo", in: user.receipt())
      let again = try await user.edit()
      try await user.click("Save", in: again)
      let rectangle = RectangleAnnotation(
        box: CGRect(x: 50, y: 60, width: 200, height: 100),
        style: user.style(of: RectangleAnnotation.self, on: picture))
      try check(await user.savedPicture(), is: try await picture.with([rectangle]), "the file")
      _ = try await user.control("Saved", in: user.receipt())
      try check(user.editorWindows.isEmpty, "saving closes the Editor")
    },

    Scenario("Bring a Capture back from the menu") { user in
      _ = try await user.captureArea()
      try await user.click("Close", in: user.thumbnail())
      _ = try await user.receipt()
      try await user.letTimePass(.seconds(6))
      try await user.wait(for: "the Receipt to leave") { user.windows.isEmpty }

      let size = "\(Int(600 * user.mac.screen.scale)) × \(Int(400 * user.mac.screen.scale))"
      try await user.chooseFromMenuBar("Recently Closed ▸ 14:05 – \(size)")
      _ = try await user.thumbnail()
      try check(!user.mac.menuBar.titles.contains("Recently Closed"), "the menu is gone when empty")
      user.capturesToLose = 1
    },

    Scenario("With the setting off, a copy keeps the Thumbnail and the Editor") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      _ = try await user.captureArea()
      try await user.click("Copy", in: user.thumbnail())
      _ = try await user.control("Copied", in: user.thumbnail())
      let editor = try await user.edit()
      try await user.click("Copy", in: editor)
      _ = try await user.control("Copied", in: editor.window)
      try check(editor.window.isVisible, "the Editor stays open")
    },
  ]
}
