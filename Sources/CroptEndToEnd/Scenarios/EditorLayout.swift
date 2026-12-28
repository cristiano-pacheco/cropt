import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// The bars of the Editor, its window and its canvas. All of it with the mouse alone.
  static let editorLayout = [
    Scenario("The Editor offers for each tool what can be changed about it") { user in
      _ = try await user.captureArea()
      let editor = try await user.edit()
      let slots = [
        "Colour", "Thickness", "Size", "Strength", "Arrow style", "Fill", "Method",
        "Font size", "Text style",
      ]
      let offered = [
        "Select": [], "Rectangle": ["Colour", "Thickness"], "Filled Rectangle": ["Colour"],
        "Ellipse": ["Colour", "Thickness", "Fill"], "Line": ["Colour", "Thickness"],
        "Arrow": ["Colour", "Thickness", "Arrow style"], "Redaction": ["Strength", "Method"],
        "Text": ["Colour", "Font size", "Text style"], "Spotlight": [],
        "Counter": ["Colour", "Size"], "Pencil": ["Colour", "Thickness"],
        "Highlighter": ["Colour", "Thickness"],
      ]
      var places: [CGFloat] = []
      for (tool, wanted) in offered.sorted(by: { $0.key < $1.key }) {
        try await editor.choose(tool)
        let shown = editor.window.controls.filter { slots.contains($0.name) }
        try check(Set(shown.map(\.name)), is: Set(wanted), "the slots of \(tool)")
        try check(editor.window.namelessControls, is: [], "the controls without a name")
        // The second place is the size of every tool, wherever the first one is empty.
        places += shown.filter { ["Thickness", "Size", "Strength", "Font size"].contains($0.name) }
          .map(\.frame.minX)
      }
      try check(Set(places).count, is: 1, "the number of places for the size")

      try await editor.choose("Text")
      try await user.click("Text style", in: editor)
      user.keepPicture(of: editor.window, as: "text-styles")
      await user.press(.escape)
      try await user.click("Font size", in: editor)
      user.keepPicture(of: editor.window, as: "text-sizes")
      await user.press(.escape)
      try await editor.choose("Arrow")
      user.keepPicture(of: editor.window, as: "arrow")
      try await user.click("Arrow style", in: editor)
      user.keepPicture(of: editor.window, as: "arrow-styles")
      try await Task.sleep(for: .milliseconds(400))
      try check(user.thumbnails.isEmpty, "a popover is no reason for the Thumbnail to return")
      try await user.click("Double", in: editor)
      try await editor.drag(from: CGPoint(x: 60, y: 300), to: CGPoint(x: 420, y: 120))
      try await user.click("Thickness", in: editor)
      user.keepPicture(of: editor.window, as: "thickness")
      await user.press(.escape)
      try await user.click("Zoom", in: editor)
      user.keepPicture(of: editor.window, as: "zoom")
      await user.press(.escape)
      let frame = editor.window.frame
      editor.window.setFrame(frame.insetBy(dx: 20, dy: 20), display: true)
      await user.settle()
      let crop = try await user.control("Crop", in: editor.window)
      for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
        let button = try find(editor.window.standardWindowButton(kind), "button of the window")
        let frame = editor.window.convertToScreen(button.convert(button.bounds, to: nil))
        try check(frame.midY, is: crop.center.y, "the middle of the buttons of the window")
      }

      // By the mouse alone.
      try await user.click("Delete", in: editor)
      try check(
        !editor.window.controls.contains { $0.isCalled("Delete") }, "Delete leaves with the arrow")
      try await user.click("Undo", in: editor)
      user.capturesToLose = 0
      try await user.click("Copy", in: editor)
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
    },

    Scenario("Done closes the Editor and brings the Thumbnail back with the edits") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Crop")
      user.keepPicture(of: editor.window, as: "crop")
      try await user.click("Cancel", in: editor)
      try await editor.choose("Filled Rectangle")
      let box = CGRect(x: 120, y: 80, width: 240, height: 120)
      try await editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
      try await user.click("Done", in: editor)

      let thumbnail = try await user.thumbnail()
      try check(user.editorWindows.isEmpty, "the Editor is closed")
      try check(user.mac.clipboard.picture == nil, "Done copies nothing")
      try await user.click("Copy", in: thumbnail)
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      let rectangle = FilledRectangleAnnotation(box: box, style: AnnotationStyle())
      try check(
        user.mac.clipboard.picture, is: try await picture.with([rectangle]), "the copied image")
    },

    Scenario("The advice of Redaction leads to Filled Rectangle, which hides all of it") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Redaction")
      user.keepPicture(of: editor.window, as: "redaction")
      try await user.click("For passwords, use Filled Rectangle", in: editor)
      let box = CGRect(x: 120, y: 80, width: 240, height: 120)
      try await editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))

      try await user.click("Save", in: editor)
      let rectangle = FilledRectangleAnnotation(box: box, style: AnnotationStyle())
      try check(await user.savedPicture(), is: try await picture.with([rectangle]), "the file")
    },

    Scenario("Pin the edited image from the Editor") { user in
      _ = try await user.captureArea()
      let editor = try await user.edit()
      try await user.click("Pin on the screen", in: editor)
      let pin = try await user.window("Pin")
      try check(pin.frame.width >= 600, "the Pin is as large as on screen")
      try check(user.editorWindows.count, is: 1, "the Editor stays open")
      user.capturesToLose = 1
    },

    Scenario("A small image opens enlarged") { user in
      let picture = try await user.captureArea(CGRect(x: 200, y: 150, width: 90, height: 40))
      let editor = try await user.edit()
      user.keepPicture(of: editor.window, as: "small")
      let width = editor.place(of: CGPoint(x: picture.width, y: 0)).x - editor.place(of: .zero).x
      try check(width >= 90 * 2, "the image is enlarged, to \(width) points")
      user.capturesToLose = 1
    },

    Scenario("Space and a drag move a large image with every tool") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await user.click("Zoom", in: editor)
      try await user.click("400%", in: editor)
      try await editor.choose("Rectangle")
      let middle = CGPoint(x: picture.width / 2, y: picture.height / 2)
      let before = editor.place(of: middle)
      await user.hold(" ")
      try await editor.drag(from: middle, to: CGPoint(x: middle.x - 20, y: middle.y))
      await user.letGo(" ")
      try check(editor.place(of: middle).x < before.x, "the image moved")
      let undo = try await user.control("Undo", in: editor.window)
      try check(!undo.isEnabled, "nothing was drawn")
      user.capturesToLose = 1
    },

    Scenario("Space let go in another window does not stay down") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      await user.hold(" ")
      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.find("the settings") {
        user.windows.first { $0 !== editor.window && $0.isKeyWindow }
      }
      await user.letGo(" ")
      settings.close()

      try await user.wait(for: "the Editor") { editor.window.isKeyWindow }
      let (start, end) = (CGPoint(x: 60, y: 80), CGPoint(x: 420, y: 300))
      try await editor.drag(from: start, to: end)
      try await user.click("Save", in: editor)
      let arrow = ArrowAnnotation(
        start: start, end: end, style: user.style(of: ArrowAnnotation.self, on: picture))
      try check(await user.savedPicture(), is: try await picture.with([arrow]), "the file")
    },

    Scenario("The Editor window moves by the empty part of its bar") { user in
      _ = try await user.captureArea()
      let editor = try await user.edit()
      let save = try await user.control("Save", in: editor.window)
      let start = CGPoint(x: save.frame.minX - 20, y: save.center.y)
      let before = editor.window.frame.origin
      await user.drag(from: start, to: CGPoint(x: start.x - 40, y: start.y - 30), in: editor.window)
      try check(
        editor.window.frame.origin, is: CGPoint(x: before.x - 40, y: before.y - 30), "the place")
      try check(editor.window.contentMinSize, is: CGSize(width: 940, height: 500), "the least size")
      user.capturesToLose = 1
    },
  ]

  static func find<Found>(_ found: Found?, _ what: String) throws -> Found {
    guard let found else { throw Failure("there is no \(what)") }
    return found
  }
}
