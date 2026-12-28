import CoreGraphics

@testable import CroptCore

extension Scenario {
  /// Leaving the Editor and coming back: no edit may get lost.
  static let leaving = [
    Scenario("A click outside the Editor brings the Thumbnail back with the edits") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await user.wait(for: "the Thumbnail to leave") { user.thumbnails.isEmpty }
      try await editor.choose("Rectangle")
      try await editor.drag(from: CGPoint(x: 50, y: 60), to: CGPoint(x: 250, y: 160))

      await user.clickAnotherApp()
      let thumbnail = try await user.thumbnail()
      try check(editor.window.isVisible, "the Editor stays where it was")
      try await user.click("Copy", in: thumbnail)
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      let first = RectangleAnnotation(
        box: CGRect(x: 50, y: 60, width: 200, height: 100),
        style: user.style(of: RectangleAnnotation.self, on: picture))
      try check(
        user.mac.clipboard.picture, is: try await picture.with([first]), "the copied image")

      try await user.click("Edit", in: user.thumbnail())
      try await user.wait(for: "the same Editor") {
        editor.window.isKeyWindow && user.editorWindows.count == 1 && user.thumbnails.isEmpty
      }
      await user.pressCommand("z")
      try await user.click("Save", in: editor)
      try check(await user.savedPicture(), is: picture, "the file after undo")
    },

    Scenario("Settings and a question: only Settings brings the Thumbnail back") { user in
      _ = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Arrow")
      try await editor.drag(from: CGPoint(x: 60, y: 80), to: CGPoint(x: 420, y: 300))

      try await user.chooseFromMenuBar("Quit Cropt")
      let question = "Quit and lose 1 capture?"
      try await user.wait(for: "the question") { user.mac.questions.current?.title == question }
      try await Task.sleep(for: .milliseconds(400))
      try check(user.thumbnails.isEmpty, "a question is no reason for the Thumbnail to return")
      try await user.answer(question, .no)

      try await user.chooseFromMenuBar("Settings…")
      _ = try await user.thumbnail()
      user.capturesToLose = 1
    },

    Scenario("A selection and the panel for a folder borrow the keyboard of the Editor") { user in
      _ = try await user.captureArea()
      let editor = try await user.edit()
      try await user.chooseFromMenuBar("Capture Area")
      let panel = try await user.selectionPanel()
      try await Task.sleep(for: .milliseconds(400))
      try check(user.thumbnails.isEmpty, "a selection is no reason for the Thumbnail to return")
      await user.press(.escape)
      try await user.wait(for: "the Editor") { !panel.isVisible && editor.window.isKeyWindow }

      user.mac.folder.keepsPanelOpen = true
      try await user.click("Save", in: editor)
      try await user.wait(for: "the panel for the folder") { user.mac.folder.isPanelOpen }
      try check(!editor.window.isKeyWindow, "the panel has the keyboard")
      try await Task.sleep(for: .milliseconds(400))
      try check(user.thumbnails.isEmpty, "a panel is no reason for the Thumbnail to return")
      user.mac.folder.closePanel()
      _ = try await user.savedPicture()
    },

    Scenario("Close the Editor while typing, open it again and change the text") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Text")
      try await editor.click(at: CGPoint(x: 100, y: 120))
      await user.type("One")
      await user.pressCommand("w")
      let thumbnail = try await user.thumbnail()
      try check(user.editorWindows.isEmpty, "the window is closed")
      try await user.click("Copy", in: thumbnail)
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      let one = user.text("One", clickedAt: CGPoint(x: 100, y: 120), on: picture)
      try check(user.mac.clipboard.picture, is: try await picture.with([one]), "the copied image")

      try await user.click("Bring Back", in: user.receipt())
      let again = try await user.edit()
      try await again.choose("Select")
      try await again.click(at: CGPoint(x: 115, y: 120))
      await user.press(.delete)
      try await user.click("Save", in: again)
      try check(await user.savedPicture(), is: picture, "the file without the text")
    },

    Scenario("Two Editors bring back their own Thumbnails") { user in
      _ = try await user.captureArea()
      let first = try await user.edit()
      await user.clickAnotherApp()
      _ = try await user.thumbnail()
      try await user.chooseFromMenuBar("Capture Area")
      try await user.selectArea(CGRect(x: 100, y: 100, width: 300, height: 200))
      try await user.wait(for: "two Thumbnails") { user.thumbnails.count == 2 }

      try await user.click("Edit", in: user.thumbnails[1])
      try await user.wait(for: "the second Editor alone without a Thumbnail") {
        user.editorWindows.count == 2 && user.thumbnails.count == 1
      }
      try await user.chooseFromMenuBar("Show \(first.window.title)")
      try await user.wait(for: "the first Editor") { first.window.isKeyWindow }
      try await user.wait(for: "the Thumbnail of the second Editor") {
        user.thumbnails.count == 1
      }
      user.capturesToLose = 2
    },
  ]
}
