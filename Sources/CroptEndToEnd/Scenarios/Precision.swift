import AppKit

@testable import CroptCore

extension Scenario {
  /// Correcting marks, and what the next Editor remembers.
  static let precision = [
    Scenario("Draw straight, move a copy, nudge it and duplicate it") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      // The first Editor starts with Arrow.
      user.modifiers = .shift
      try await editor.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 110))
      user.modifiers = .option
      try await editor.drag(from: CGPoint(x: 150, y: 100), to: CGPoint(x: 150, y: 180))
      user.modifiers = []
      await user.press(.right)
      await user.press(.down, .shift)
      user.keepPicture(of: editor.window, as: "arrow")
      try await user.click("Duplicate", in: editor)

      try await user.click("Save", in: editor)
      let style = user.style(of: ArrowAnnotation.self, on: picture)
      let gap = 12 * user.mac.screen.scale
      let arrows = [
        CGPoint(x: 100, y: 100), CGPoint(x: 101, y: 190), CGPoint(x: 101 + gap, y: 190 + gap),
      ].map {
        ArrowAnnotation(start: $0, end: CGPoint(x: $0.x + 200, y: $0.y), style: style)
      }
      try check(await user.savedPicture(), is: try await picture.with(arrows), "the file")
    },

    Scenario("⇧ pressed while the pointer rests in a drag makes the arrow straight") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      let start = CGPoint(x: 100, y: 100)
      try editor.press(at: start)
      editor.move(to: CGPoint(x: 300, y: 110))
      await user.changeModifiers(to: .shift)
      user.release()
      await user.settle()
      user.modifiers = []

      try await user.click("Save", in: editor)
      let arrow = ArrowAnnotation(
        start: start, end: CGPoint(x: 300, y: 100),
        style: user.style(of: ArrowAnnotation.self, on: picture))
      try check(await user.savedPicture(), is: try await picture.with([arrow]), "the file")
    },

    Scenario("The menu of a mark changes the order, copies and deletes") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Filled Rectangle")
      try await editor.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200))
      user.keepPicture(of: editor.window, as: "box")
      try await user.click("Colour", in: editor)
      try await user.click("Blue", in: editor)
      // It moves the selected one, although the tool draws.
      try await editor.drag(from: CGPoint(x: 200, y: 150), to: CGPoint(x: 220, y: 170))
      try await editor.drag(from: CGPoint(x: 60, y: 60), to: CGPoint(x: 160, y: 160))
      try await user.click("Colour", in: editor)
      try await user.click("Red", in: editor)

      try await editor.choose("Bring to Front", at: CGPoint(x: 300, y: 200))
      try await editor.choose("Duplicate", at: CGPoint(x: 300, y: 200))
      try await editor.choose("Delete", at: CGPoint(x: 320, y: 220))
      try await user.click("Save", in: editor)

      var blue = AnnotationStyle()
      blue.color = try color("Blue")
      let boxes = [
        FilledRectangleAnnotation(
          box: CGRect(x: 60, y: 60, width: 100, height: 100), style: AnnotationStyle()),
        FilledRectangleAnnotation(
          box: CGRect(x: 120, y: 120, width: 200, height: 100), style: blue),
      ]
      try check(await user.savedPicture(), is: try await picture.with(boxes), "the file")
    },

    Scenario("The next Editor starts with the tool, colour and size used last") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      let first = try await user.edit()
      try await first.choose("Line")
      try await user.click("Colour", in: first)
      try await user.click("Blue", in: first)
      try await user.click("Thickness", in: first)
      try await user.click("Extra large", in: first)
      try await user.click("Done", in: first)
      _ = try await user.thumbnail()

      let picture = try await user.captureArea()
      let next = try await user.edit()
      try await next.drag(from: CGPoint(x: 60, y: 80), to: CGPoint(x: 420, y: 300))
      try await user.click("Save", in: next)
      var style = user.style(of: LineAnnotation.self, on: picture, step: .extraLarge)
      style.color = try color("Blue")
      let line = LineAnnotation(
        start: CGPoint(x: 60, y: 80), end: CGPoint(x: 420, y: 300), style: style)
      try check(await user.savedPicture(), is: try await picture.with([line]), "the file")
    },
  ]
}
