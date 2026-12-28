import CoreGraphics

@testable import CroptCore

extension Scenario {
  /// The windows of the Editors: opening, closing, and losing the keyboard.
  static let editorWindows = [
    Scenario("The Thumbnail waits while its Editor is open") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      let editor = try await user.edit()
      try check(user.thumbnails.isEmpty, "the Thumbnail is hidden")
      await user.pressCommand("w")
      _ = try await user.thumbnail()
      try check(!editor.window.isVisible, "the Editor is closed")
    },

    Scenario("Close an Editor with changes") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Counter")
      try await editor.click(at: CGPoint(x: 200, y: 200))
      await user.pressCommand("w")
      _ = try await user.thumbnail()
      try check(user.mac.questions.current == nil, "closing asks nothing")
      try check(!editor.window.isVisible, "the Editor is closed")
    },

    Scenario("Click another app and come back to the Editor") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Arrow")
      await user.clickAnotherApp()
      try check(!editor.window.isKeyWindow, "the Editor lost the keyboard")
      try check(editor.window.isVisible, "the Editor is still on screen")

      // The first click only brings the window back.
      try await editor.click(at: CGPoint(x: 100, y: 100))
      try check(editor.window.isKeyWindow, "the Editor has the keyboard again")
      try await editor.drag(from: CGPoint(x: 60, y: 80), to: CGPoint(x: 420, y: 300))
      await user.clickAnotherApp()
      try await user.chooseFromMenuBar("Show Editor 1 (\(picture.width) × \(picture.height))")
      try check(editor.window.isKeyWindow, "the menu gives the Editor the keyboard")

      try await user.click("Save", in: editor)
      let arrow = ArrowAnnotation(
        start: CGPoint(x: 60, y: 80), end: CGPoint(x: 420, y: 300),
        style: user.style(of: ArrowAnnotation.self, on: picture))
      try check(await user.savedPicture(), is: try await picture.with([arrow]), "the file")
    },

    Scenario("Three Editors keep their images apart") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      var pages: [(editor: EditorPage, picture: Picture)] = []
      for place in 0..<3 {
        let area = User.usualArea.offsetBy(dx: CGFloat(40 * place), dy: CGFloat(30 * place))
        let picture = try await user.captureArea(area)
        pages.append((try await user.edit(), picture))
        try await user.wait(for: "the Thumbnails of the other Editors") {
          user.thumbnails.count == place
        }
      }
      try check(user.editorWindows.count, is: 3, "the number of Editors")
      let (middle, picture) = pages[1]
      let size = "(\(picture.width) × \(picture.height))"
      try await user.chooseFromMenuBar("Show Editor 2 \(size)")
      try check(middle.window.isKeyWindow, "the menu gives Editor 2 the keyboard")
      try await middle.choose("Line")
      try await middle.drag(from: CGPoint(x: 40, y: 40), to: CGPoint(x: 300, y: 40))
      let line = LineAnnotation(
        start: CGPoint(x: 40, y: 40), end: CGPoint(x: 300, y: 40),
        style: user.style(of: LineAnnotation.self, on: picture))

      for (index, page) in pages.enumerated() {
        try await user.chooseFromMenuBar("Show Editor \(index + 1) \(size)")
        try await user.click("Save", in: page.editor)
        let wanted = index == 1 ? try await page.picture.with([line]) : page.picture
        try check(
          try await user.savedPicture(number: index + 1), is: wanted, "file \(index + 1)")
      }
      await user.pressCommand("w")
      try await user.wait(for: "Editor 3 to close") { user.editorWindows.count == 2 }
      try await user.wait(for: "the Thumbnails of the Editors without the keyboard") {
        user.thumbnails.count == 2
      }
    },

    Scenario("Open Cropt again while Editors are open") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      let editor = try await user.edit()
      await user.clickAnotherApp()
      await user.openCroptAgain()
      _ = try await user.window("General")
      try check(editor.window.isVisible, "the Editor is on screen")
      try check(user.windows.first?.title, is: "General", "the window in front")
    },
  ]
}
