import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// Drawing in the Editor, and how the result leaves it.
  static let editing = [
    Scenario("Draw an arrow and save it") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Arrow")
      try await editor.drag(from: CGPoint(x: 60, y: 80), to: CGPoint(x: 420, y: 300))

      try await user.click("Save", in: editor)
      let arrow = ArrowAnnotation(
        start: CGPoint(x: 60, y: 80), end: CGPoint(x: 420, y: 300),
        style: user.style(of: ArrowAnnotation.self, on: picture))
      try check(await user.savedPicture(), is: try await picture.with([arrow]), "the file")
      _ = try await user.control("Saved", in: editor.window)
      try await user.click("Copy", in: editor)
      _ = try await user.control("Copied", in: editor.window)
    },

    Scenario("A long text ends its lines where the insertion point does") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      let editor = try await user.edit()
      let model = try find((editor.window as? EditorWindow)?.editor, "the model of the Editor")
      let texts = [
        "The quick brown fox jumps over the lazy dog, twice a day and never on Sundays",
        "Averyveryveryveryveryveryveryverylongwordthatfitsnowhere and then some more words",
        "Wide   spaces, a-hyphen-in-a-compound-word, (brackets) / slashes, 1,234.56 and “quotes”",
        "Não há ação sem atenção – 日本語の文章はどこでも改行できます 👩‍👩‍👧 emoji",
      ]
      for (index, text) in texts.enumerated() {
        try await editor.choose("Text")
        try await editor.click(at: CGPoint(x: 300 + index * 45, y: 40 + index * 70))
        let view = try find(
          editor.window.allViews.lazy.compactMap { $0 as? EditorTextView }.first, "the text view")
        view.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        await user.settle()
        let field = try find(model.typingField, "the text")
        let layout = try find(unsafe view.layoutManager, "the layout")
        let container = try find(unsafe view.textContainer, "the container")
        layout.ensureLayout(for: container)
        let lines = { (height: CGFloat) in Int((height / field.lineHeight).rounded()) }
        let wanted = lines(layout.usedRect(for: container).height)
        try check(wanted > 1, "“\(text)” needs more than one line")
        try check(lines(field.box.height), is: wanted, "the lines of “\(text)”")
        for _ in 1...3 { await user.press(.escape) }
      }
    },

    Scenario("Bend an arrow, give it two heads, and move an end") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Arrow")
      try await editor.drag(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 400, y: 200))
      try await editor.drag(from: CGPoint(x: 250, y: 200), to: CGPoint(x: 250, y: 280))
      try await user.click("Arrow style", in: editor)
      try await user.click("Double", in: editor)
      try await editor.drag(from: CGPoint(x: 400, y: 200), to: CGPoint(x: 450, y: 120))

      try await user.click("Save", in: editor)
      var style = user.style(of: ArrowAnnotation.self, on: picture)
      style[.arrow] = .double
      var arrow = ArrowAnnotation(
        start: CGPoint(x: 100, y: 200), end: CGPoint(x: 400, y: 200), style: style)
      arrow.middle = CGPoint(x: 250, y: 280)
      arrow.end = CGPoint(x: 450, y: 120)
      try check(await user.savedPicture(), is: try await picture.with([arrow]), "the file")
    },

    Scenario("Choose a colour and a thickness for a rectangle, move it and copy it") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Rectangle")
      try await user.click("Colour", in: editor)
      try await user.click("Blue", in: editor)
      try await user.click("Thickness", in: editor)
      try await user.click("Extra large", in: editor)
      try await editor.drag(from: CGPoint(x: 50, y: 60), to: CGPoint(x: 250, y: 160))
      // By its edge, between two handles.
      try await editor.choose("Select")
      try await editor.drag(from: CGPoint(x: 50, y: 85), to: CGPoint(x: 90, y: 105))

      try await user.click("Copy", in: editor)
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      var style = user.style(of: RectangleAnnotation.self, on: picture, step: .extraLarge)
      style.color = try color("Blue")
      let rectangle = RectangleAnnotation(
        box: CGRect(x: 90, y: 80, width: 200, height: 100), style: style)
      try check(
        user.mac.clipboard.picture, is: try await picture.with([rectangle]), "the copied image")
    },

    Scenario("Write a text, change it and save it with the keyboard") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Text")
      try await editor.click(at: CGPoint(x: 100, y: 120))
      await user.type("Olá 4")
      await user.press(.delete)
      await user.type("42")
      // The clipboard of the test, and never the one of this Mac.
      await user.pressCommand("a")
      await user.pressCommand("c")
      try check(user.mac.clipboard.text, is: "Olá 42", "the copied text")
      await user.pressCommand("v")
      await user.press(.escape)

      await user.pressCommand("s")
      let saved = try await user.savedPicture()
      let text = user.text("Olá 42", clickedAt: CGPoint(x: 100, y: 120), on: picture)
      try check(saved, is: try await picture.with([text]), "the file")
    },

    Scenario("Change the look and the size of a text while typing it") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Text")
      try await editor.click(at: CGPoint(x: 100, y: 120))
      await user.type("let")
      for (slot, choice) in [
        ("Text style", "Code label"), ("Font size", "24 pt"), ("Colour", "Yellow"),
      ] {
        try await user.click(slot, in: editor)
        try await user.click(choice, in: editor)
      }
      await user.type(" ")
      // Typing on closes a popover, and no letter is lost.
      try await user.click("Colour", in: editor)
      await user.type("x")
      await user.press(.escape)

      try await user.click("Save", in: editor)
      var text = user.text("let x", clickedAt: CGPoint(x: 100, y: 120), on: picture)
      text.style[.textStyle] = .codeLabel
      text.style.color = try color("Yellow")
      text.style.thickness = 24 * user.mac.screen.scale
      try check(await user.savedPicture(), is: try await picture.with([text]), "the file")
    },

    Scenario("Draw on an enlarged image") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await user.click("Zoom", in: editor)
      try await user.click("200%", in: editor)
      await user.pressCommand("=")
      await user.pressCommand("-")
      try check(
        try await user.control("Zoom", in: editor.window).value as? String, is: "200%", "the zoom")
      try await editor.choose("Ellipse")
      // The middle stays in the window.
      let box = CGRect(
        x: picture.width / 2 - 50, y: picture.height / 2 - 30, width: 100, height: 60)
      try await editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))

      try await user.click("Save", in: editor)
      let ellipse = EllipseAnnotation(
        box: box, style: user.style(of: EllipseAnnotation.self, on: picture))
      try check(await user.savedPicture(), is: try await picture.with([ellipse]), "the file")
    },

    Scenario("Undo and redo with the keyboard and the buttons") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      let undo = try await user.control("Undo", in: editor.window)
      try check(!undo.isEnabled, "Undo is disabled before the first change")
      try await editor.choose("Line")
      try await editor.drag(from: CGPoint(x: 40, y: 40), to: CGPoint(x: 300, y: 40))
      try await editor.drag(from: CGPoint(x: 40, y: 90), to: CGPoint(x: 300, y: 90))
      await user.pressCommand("z")
      try await user.click("Undo", in: editor)
      try await user.click("Redo", in: editor)
      await user.pressCommand("Z")
      await user.pressCommand("z")

      try await user.click("Save", in: editor)
      let line = LineAnnotation(
        start: CGPoint(x: 40, y: 40), end: CGPoint(x: 300, y: 40),
        style: user.style(of: LineAnnotation.self, on: picture))
      try check(await user.savedPicture(), is: try await picture.with([line]), "the file")
    },

    Scenario("A Redaction leaves nothing of what it hides in the file") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Redaction")
      let secret = CGRect(x: 120, y: 80, width: 240, height: 120)
      try await editor.drag(
        from: CGPoint(x: secret.minX, y: secret.minY), to: CGPoint(x: secret.maxX, y: secret.maxY))

      try await user.click("Save", in: editor)
      let saved = try await user.savedPicture()
      let difference = saved.difference(from: picture)
      try check(difference?.area, is: secret, "the part that changed")
      // Its colours are random, so a few pixels can be the same by chance.
      let same = saved.countOfSamePixels(as: picture, in: secret)
      try check(same < Int(secret.width * secret.height) / 1000, "\(same) pixels are not hidden")
    },

    Scenario("Arrow, text, Redaction and crop in one image") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Arrow")
      try await editor.drag(from: CGPoint(x: 400, y: 330), to: CGPoint(x: 200, y: 240))
      try await editor.choose("Text")
      try await editor.click(at: CGPoint(x: 150, y: 300))
      await user.type("Look")
      try await editor.choose("Redaction")
      let secret = CGRect(x: 420, y: 60, width: 100, height: 80)
      try await editor.drag(
        from: CGPoint(x: secret.minX, y: secret.minY), to: CGPoint(x: secret.maxX, y: secret.maxY))
      try await editor.choose("Crop")
      let crop = CGRect(x: 100, y: 50, width: 450, height: 300)
      try await editor.drag(
        from: CGPoint(x: crop.minX, y: crop.minY), to: CGPoint(x: crop.maxX, y: crop.maxY))
      await user.press(.enter)

      try await user.click("Save", in: editor)
      let saved = try await user.savedPicture()
      let arrow = ArrowAnnotation(
        start: CGPoint(x: 400, y: 330), end: CGPoint(x: 200, y: 240),
        style: user.style(of: ArrowAnnotation.self, on: picture))
      let text = user.text("Look", clickedAt: CGPoint(x: 150, y: 300), on: picture)
      let wanted = try await picture.with([arrow, text], croppedTo: crop)
      let hidden = secret.offsetBy(dx: -crop.minX, dy: -crop.minY)
      try check(
        saved.covering(hidden), is: wanted.covering(hidden), "the file beside the Redaction")
      let same = saved.countOfSamePixels(as: wanted, in: hidden)
      try check(same < Int(hidden.width * hidden.height) / 1000, "\(same) pixels are not hidden")
    },

    Scenario("Drag the edited image into another app") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Arrow")
      try await editor.drag(from: CGPoint(x: 60, y: 80), to: CGPoint(x: 420, y: 300))
      let arrow = ArrowAnnotation(
        start: CGPoint(x: 60, y: 80), end: CGPoint(x: 420, y: 300),
        style: user.style(of: ArrowAnnotation.self, on: picture))
      let wanted = try await picture.with([arrow])

      user.mac.drops.areAccepted = false
      try await user.dragOut("Edited image", of: editor.window)
      user.mac.drops.areAccepted = true
      try await user.dragOut("Edited image", of: editor.window)
      try check(user.mac.drops.pictures.first, is: wanted, "the dropped file")
      await user.pressCommand("w")
      _ = try await user.thumbnail()
      try check(user.mac.temporaryFiles.count, is: 1, "the number of temporary files")
    },

    Scenario("A drag from the Editor starts at once") { user in
      try user.mac.settings.set(.imageFormat, to: .jpg)
      let picture = try await user.captureArea(CGRect(x: 0, y: 0, width: 1440, height: 900))
      let editor = try await user.edit()
      try await editor.choose("Arrow")
      try await editor.drag(from: CGPoint(x: 60, y: 80), to: CGPoint(x: 420, y: 300))
      try await user.hover(over: "Edited image", in: editor.window)
      try await user.checkThatDragStartsAtOnce(
        "Edited image", of: editor.window, showing: picture)
    },
  ]

  static func color(_ name: String) throws -> AnnotationColor {
    guard let color = AnnotationColor.palette.first(where: { $0.name == name })?.color else {
      throw Failure("there is no colour “\(name)”")
    }
    return color
  }
}
