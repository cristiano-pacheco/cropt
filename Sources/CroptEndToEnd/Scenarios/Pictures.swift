import AppKit

@testable import CroptApp
@testable import CroptCore

/// Every surface and state, compared with the approved pictures in `Tests/Pictures`. The names of
/// the pictures say what is on them.
extension Scenario {
  static let pictures =
    editorPictures + markPictures + thumbnailPictures + overlayPictures + settingsPictures
    + accessibilityPictures

  // MARK: Editor

  private static let editorPictures = [
    Scenario("Pictures of the Editor while drawing", showing: .light) { user in
      let editor = try await user.editExample()
      let window = editor.window
      try await user.checkPicture(of: window, as: "editor/idle")
      try await user.addExampleMarks(in: editor)
      try await user.checkPicture(of: window, as: "editor/arrow-selected")
      try await editor.choose("Select")
      try await editor.click(at: user.pixels(800, 86))
      try await user.checkPicture(of: window, as: "editor/box-selected")
      try await editor.choose("Text")
      try await editor.click(at: user.pixels(300, 440))
      await user.type("Typing")
      try await user.checkPicture(of: window, as: "editor/typing")
    },

    Scenario("Pictures of what the Editor offers for each tool", showing: .light) { user in
      let editor = try await user.editExample()
      let window = editor.window
      let top = CGRect(
        x: window.frame.minX, y: window.frame.maxY - 260, width: window.frame.width, height: 260)
      let slots = [
        ("Arrow", "Colour", "colours"), ("Arrow", "Thickness", "thickness"),
        ("Arrow", "Arrow style", "arrow-styles"), ("Text", "Font size", "font-sizes"),
        ("Text", "Text style", "text-styles"), ("Ellipse", "Fill", "fill"),
        ("Redaction", "Method", "redaction"),
      ]
      for (tool, slot, name) in slots {
        try await editor.choose(tool)
        try await user.click(slot, in: editor)
        try await user.checkPicture(of: window, as: "editor/\(name)", part: top)
        await user.press(.escape)
      }
      let bottom = CGRect(origin: window.frame.origin, size: CGSize(width: 420, height: 260))
      try await user.click("Zoom", in: editor)
      try await user.checkPicture(of: window, as: "editor/zoom", part: bottom)
    },

    Scenario("Pictures of a crop", showing: .light) { user in
      let editor = try await user.editExample()
      let window = editor.window
      try await user.addExampleMarks(in: editor)
      try await editor.choose("Crop")
      try await user.checkPicture(of: window, as: "editor/crop-start")
      try await user.click("Proportions", in: editor)
      try await user.checkPicture(
        of: window, as: "editor/crop-proportions",
        part: CGRect(
          x: window.frame.minX, y: window.frame.maxY - 360, width: window.frame.width, height: 360))
      try await user.click("16:9", in: editor)
      try editor.press(at: user.pixels(300, 78))
      editor.move(to: user.pixels(860, 393))
      await user.settle()
      try await user.checkPicture(of: window, as: "editor/crop")
      user.release()
      await user.settle()
      try await user.click("Width", in: editor)
      await user.type("9999")
      await user.press(.enter)
      try await user.checkPicture(
        of: window, as: "editor/crop-wrong",
        part: CGRect(
          x: window.frame.minX, y: window.frame.maxY - 60, width: window.frame.width, height: 60))
      await user.press(.escape)
      try await user.click("Apply", in: editor)
      user.leaveAll()
      try await user.checkPicture(of: window, as: "editor/cropped")
    },

    Scenario("Pictures of a small image in the Editor", showing: .light) { user in
      user.capturesToLose = 1
      _ = try await user.captureArea(ExampleScreen.button)
      try await user.checkPicture(of: user.thumbnail(), as: "thumbnail/tiny")
      let editor = try await user.edit()
      try await user.checkPicture(of: editor.window, as: "editor/small")
    },
  ]

  // MARK: Marks

  private static let markPictures = [
    Scenario("Pictures of every mark", showing: .light) { user in
      let editor = try await user.editExample()
      for (tool, start, end) in [
        ("Rectangle", (240, 100), (440, 160)), ("Filled Rectangle", (520, 190), (700, 216)),
        ("Ellipse", (820, 178), (920, 226)), ("Line", (250, 262), (450, 262)),
        ("Arrow", (500, 400), (760, 150)), ("Pencil", (250, 310), (330, 300)),
        ("Highlighter", (248, 334), (420, 334)), ("Redaction", (510, 316), (720, 392)),
      ] {
        try await editor.choose(tool)
        try await editor.drag(from: user.pixels(start.0, start.1), to: user.pixels(end.0, end.1))
      }
      try await editor.choose("Counter")
      for x in [270, 310, 350] { try await editor.click(at: user.pixels(x, 380)) }
      try await editor.choose("Text")
      for (index, style) in ["White label", "Label", "Outlined", "Plain", "Code label"]
        .enumerated()
      {
        try await user.click("Text style", in: editor)
        try await user.click(style, in: editor)
        try await editor.click(at: user.pixels(250, 414 + index * 27))
        await user.type(style)
        // Leaves the typing, then the text, so the next style is not for this one.
        for _ in 1...2 { await user.press(.escape) }
        try await editor.choose("Text")
      }
      try await user.click("Text style", in: editor)
      try await user.click("Label", in: editor)
      try await user.click("Colour", in: editor)
      try await user.click("Blue", in: editor)
      try await editor.click(at: user.pixels(640, 440))
      await user.type("A long note goes on in the next line at the edge of the image")
      for _ in 1...3 { await user.press(.escape) }
      // Cropt changes the colours of a Redaction at random, so what is under it stays unknown.
      let corners = [user.pixels(505, 311), user.pixels(725, 397)].map(editor.place)
      let redaction = CGRect(
        x: corners[0].x, y: corners[1].y, width: corners[1].x - corners[0].x,
        height: corners[0].y - corners[1].y)
      try await user.checkPicture(of: editor.window, as: "marks/all", random: redaction)
    },

    Scenario("Pictures of a Spotlight and of arrows", showing: .light) { user in
      let editor = try await user.editExample()
      try await editor.choose("Spotlight")
      try await editor.drag(from: user.pixels(690, 84), to: user.pixels(926, 174))
      try await editor.choose("Arrow")
      for (index, style) in ["Tapered", "Straight", "Double"].enumerated() {
        try await user.click("Arrow style", in: editor)
        try await user.click(style, in: editor)
        let x = 240 + index * 220
        try await editor.drag(from: user.pixels(x, 300), to: user.pixels(x + 160, 220))
        try await editor.drag(from: user.pixels(x, 400), to: user.pixels(x + 40, 380))
        try await editor.drag(from: user.pixels(x + 90, 400), to: user.pixels(x + 104, 394))
      }
      for _ in 1...2 { await user.press(.escape) }
      try await user.checkPicture(of: editor.window, as: "marks/spotlight")
    },
  ]

  // MARK: Thumbnail, Receipt and Pin

  private static let thumbnailPictures = [
    Scenario("Pictures of a Thumbnail", showing: .light) { user in
      _ = try await user.captureArea(ExampleScreen.light.page)
      let thumbnail = try await user.thumbnail()
      try await user.checkPicture(of: thumbnail, as: "thumbnail/rest")
      try await user.hover(over: "Copy", in: thumbnail)
      try await user.checkPicture(of: thumbnail, as: "thumbnail/hover")
      user.leaveAll()
      let editor = try await user.edit()
      try await user.addExampleMarks(in: editor)
      try await user.click("Done", in: editor)
      user.leaveAll()
      try await user.checkPicture(of: user.thumbnail(), as: "thumbnail/edited")
      try await user.click("Copy", in: user.thumbnail())
      try await user.checkPicture(of: user.receipt(), as: "receipt/copied")
    },

    Scenario("Pictures of a dark Capture", showing: .dark) { user in
      user.capturesToLose = 1
      _ = try await user.captureArea(ExampleScreen.dark.page)
      let thumbnail = try await user.thumbnail()
      try await user.checkPicture(of: thumbnail, as: "thumbnail/dark")
      try await user.hover(over: "Edit", in: thumbnail)
      try await user.checkPicture(of: thumbnail, as: "thumbnail/dark-hover")
      try await user.click("Close", in: thumbnail)
      try await user.checkPicture(of: user.receipt(), as: "receipt/closed")
      try await user.click("Undo", in: user.receipt())
      _ = try await user.thumbnail()
    },

    // No scenario can make the drawing slow, so the view gets a Thumbnail without a picture.
    Scenario("Pictures of a Thumbnail that waits for its picture", showing: .light) { user in
      let info = CaptureInfo(takenAt: user.mac.clock.now, pixelsPerPoint: user.mac.screen.scale)
      guard let image = Picture.ofPlaces(width: 300, height: 200)?.image,
        let original = Export(encoding: image, info: info)
      else { throw Failure("there is no image") }
      let size = ThumbnailSize.medium.points
      let view = ThumbnailView(
        thumbnail: Thumbnail(
          id: .init(number: 1), preview: nil, sizeOnScreen: size, original: original),
        size: size,
        handlers: ThumbnailHandlers(
          perform: { _, _ in }, bringBack: { _ in }, holdReceipt: { _, _ in },
          prepareForDragging: { _ in }, fileForDragging: { _ in nil }, dragEnded: { _, _ in }))
      let window = FloatingPanel(frame: CGRect(origin: CGPoint(x: 40, y: 40), size: size))
      window.contentView = view
      window.orderFrontRegardless()
      try await Task.sleep(for: .milliseconds(400))
      try await user.checkPicture(of: window, as: "thumbnail/updating")
      window.close()
    },

    Scenario("Pictures of a small Thumbnail", showing: .light) { user in
      user.capturesToLose = 1
      try user.mac.settings.set(.thumbnailSize, to: .small)
      _ = try await user.captureArea(ExampleScreen.light.page)
      let thumbnail = try await user.thumbnail()
      try await user.hover(over: "Pin", in: thumbnail)
      try await user.checkPicture(of: thumbnail, as: "thumbnail/small-hover")
    },

    Scenario("Pictures of a tall Capture in a large Thumbnail", showing: .tall) { user in
      user.capturesToLose = 1
      try user.mac.settings.set(.thumbnailSize, to: .large)
      _ = try await user.captureArea(ExampleScreen.tall.page)
      let thumbnail = try await user.thumbnail()
      try await user.checkPicture(of: thumbnail, as: "thumbnail/large-tall")
      try await user.hover(over: "Capture", in: thumbnail)
      try await user.checkPicture(of: thumbnail, as: "thumbnail/large-hover")
    },

    Scenario("Pictures of a Pin", showing: .light) { user in
      user.capturesToLose = 1
      _ = try await user.captureArea(CGRect(x: 460, y: 240, width: 480, height: 280))
      try await user.click("Pin", in: user.thumbnail())
      let pin = try await user.window("Pin")
      try await user.checkPicture(of: pin, as: "pin/rest")
      try await user.hover(over: "Pinned capture", in: pin)
      try await user.checkPicture(of: pin, as: "pin/hover")
    },
  ]

  // MARK: Over the screen

  private static let overlayPictures = [
    Scenario("Pictures of selecting an area", showing: .light) { user in
      try user.mac.settings.set(.showsMagnifier, to: true)
      try user.mac.settings.set(.showsCrosshair, to: true)
      try await user.chooseFromMenuBar("Capture Area")
      let panel = try await user.selectionPanel()
      let screen = panel.frame
      let middle = CGRect(
        x: screen.midX - 160, y: user.place(CGPoint(x: 0, y: 910)).y, width: 320, height: 100)
      try await user.checkOverlay(panel, as: "overlay/hint", part: middle)
      user.press(at: user.place(CGPoint(x: 440, y: 230)), in: panel)
      user.move(to: user.place(CGPoint(x: 940, y: 520)))
      await user.settle()
      let around = CGRect(x: 400, y: user.place(CGPoint(x: 0, y: 700)).y, width: 760, height: 510)
      try await user.checkOverlay(panel, as: "overlay/area", part: around)
      await user.press(.escape)
      user.release()
      await user.settle()
    },

    Scenario("Pictures of choosing a window and of the Self-Timer", showing: .light) { user in
      user.capturesToLose = 1
      let page = ExampleScreen.light.page
      user.mac.screen.windows = [
        ScreenWindow(id: 7, frame: page, layer: 0, opacity: 1, isCropt: false)
      ]
      try await user.chooseFromMenuBar("Capture Window")
      let panel = try await user.selectionPanel()
      user.movePointer(to: user.place(CGPoint(x: 500, y: 400)), in: panel)
      await user.settle()
      try await user.checkOverlay(
        panel, as: "overlay/window",
        part: CGRect(
          x: page.minX - 60, y: user.place(CGPoint(x: 0, y: page.maxY + 60)).y,
          width: page.width + 120, height: page.height + 120))
      await user.press(.escape)

      try await user.chooseFromMenuBar("Capture Area with Self-Timer")
      try await user.selectArea(page)
      let timer = try await user.window("Self-Timer")
      try await user.checkPicture(of: timer, as: "overlay/self-timer")
      try await user.letTimePass(.seconds(5))
      _ = try await user.thumbnail()
    },

    Scenario("Pictures of a scrolling Capture", showing: .light) { user in
      try await user.chooseFromMenuBar("Capture Scrolling Content")
      try await user.selectArea(ExampleScreen.light.page)
      let controls = try await user.find("the scrolling controls") {
        user.windows.first { !$0.controls.filter { $0.isCalled("Finish") }.isEmpty }
      }
      try await user.checkPicture(of: controls, as: "overlay/scrolling")
      try await user.click("Finish", in: controls)
      _ = try await user.thumbnail()
      user.capturesToLose = 1
    },
  ]

  // MARK: Settings

  private static let settingsPictures = [
    Scenario("Pictures of the settings", showing: .light) { user in
      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.window("General")
      try await user.checkPicture(of: settings, as: "settings/general")
      for tab in ["Shortcuts", "Quick Access", "Screenshots", "Annotate", "Advanced", "About"] {
        try await user.click(tab, in: settings)
        _ = try await user.window(tab)
        let name = tab.lowercased().replacing(" ", with: "-")
        try await user.checkPicture(of: settings, as: "settings/\(name)")
      }
    }
  ]
}

extension Scenario {
  // MARK: Accessibility

  fileprivate static let accessibilityPictures = [
    Scenario("Pictures with Increase Contrast and Reduce Motion", showing: .light) { user in
      let isOn: @convention(block) (AnyObject) -> Bool = { _ in true }
      for name in ["IncreaseContrast", "ReduceMotion"] {
        MethodReplacement.replace(
          "accessibilityDisplayShould\(name)", of: NSWorkspace.self, with: isOn)
      }
      _ = try await user.captureArea(ExampleScreen.light.page)
      let thumbnail = try await user.thumbnail()
      try await user.hover(over: "Copy", in: thumbnail)
      try await user.checkPicture(of: thumbnail, as: "contrast/thumbnail")
      user.leaveAll()
      let editor = try await user.edit()
      try await user.click("Arrow style", in: editor)
      try await user.checkPicture(of: editor.window, as: "contrast/editor")
      await user.press(.escape)
      try await user.click("Done", in: editor)
      user.leaveAll()
      try await user.click("Copy", in: user.thumbnail())
      try await user.checkPicture(of: user.receipt(), as: "contrast/receipt")
      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.window("General")
      try await user.click("Quick Access", in: settings)
      try await user.checkPicture(of: settings, as: "contrast/settings")
    },

    Scenario("Pictures of the smallest Editor, and Tab leaves the image", showing: .light) { user in
      let editor = try await user.editExample()
      let window = editor.window
      window.setContentSize(window.contentMinSize)
      await user.settle()
      try await user.checkPicture(of: window, as: "editor/smallest")
      try await editor.choose("Crop")
      // Tab reaches buttons only when the person at this Mac turned that on, and fields always.
      await user.press(.tab)
      try check(
        window.firstResponder is NSTextView, "Tab goes from the image to a size of the crop")
      try await user.checkPicture(of: window, as: "editor/crop-smallest")
    },
  ]
}

extension User {
  /// Captures the example app and opens its Editor.
  fileprivate func editExample() async throws -> EditorPage {
    capturesToLose = 1
    _ = try await captureArea(ExampleScreen.light.page)
    return try await edit()
  }

  /// A place on the example app, which is in points, as a place on the image.
  fileprivate func pixels(_ x: Int, _ y: Int) -> CGPoint {
    CGPoint(x: CGFloat(x) * mac.screen.scale, y: CGFloat(y) * mac.screen.scale)
  }

  /// The box, the arrow and the label of `docs/design/mockups/editor-arrow.png`.
  fileprivate func addExampleMarks(in editor: EditorPage) async throws {
    try await editor.choose("Rectangle")
    try await editor.drag(from: pixels(690, 86), to: pixels(926, 172))
    try await editor.choose("Text")
    try await editor.click(at: pixels(376, 379))
    await type("Chase this one")
    try await editor.choose("Arrow")
    try await editor.drag(from: pixels(540, 366), to: pixels(732, 182))
    try await editor.drag(from: pixels(636, 274), to: pixels(674, 288))
  }

  /// Moves the pointer away from every window of Cropt.
  fileprivate func leaveAll() {
    guard let window = windows.first else { return }
    movePointer(to: CGPoint(x: 860, y: 1100), in: window)
  }

  /// Compares what a selection draws, over the screen that is under it.
  fileprivate func checkOverlay(_ panel: NSWindow, as name: String, part: CGRect) async throws {
    step("look at \(name)")
    try await waitUntilBackgroundRests()
    let picture = try await restingDrawing {
      drawing(of: panel, part: part, over: mac.screen.picture)
    }
    checkPicture(picture, as: name)
  }
}
