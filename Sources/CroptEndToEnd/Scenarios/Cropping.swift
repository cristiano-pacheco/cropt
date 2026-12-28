import CoreGraphics

@testable import CroptCore

extension Scenario {
  static let cropping = [
    Scenario("Crop an image, resize the crop and save it") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 400, y: 280))
      try await editor.drag(from: CGPoint(x: 400, y: 280), to: CGPoint(x: 460, y: 310))
      await user.press(.enter)

      try await user.click("Save", in: editor)
      let crop = CGRect(x: 100, y: 80, width: 360, height: 230)
      try check(await user.savedPicture(), is: picture.cropped(to: crop), "the file")
    },

    Scenario("Crop from the corner of the image") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 6, y: 6), to: CGPoint(x: 300, y: 250))
      try await user.click("Apply", in: editor)

      try await user.click("Save", in: editor)
      let crop = CGRect(x: 6, y: 6, width: 294, height: 244)
      try check(await user.savedPicture(), is: picture.cropped(to: crop), "the file")
    },

    Scenario("Start the first crop at every corner and edge") { user in
      // This one does not fit in the window at 100%.
      let picture = try await user.captureArea(CGRect(x: 20, y: 50, width: 1400, height: 800))
      let editor = try await user.edit()
      try await editor.choose("Crop")
      let (width, height) = (CGFloat(picture.width), CGFloat(picture.height))
      let end = CGPoint(x: (width * 0.4).rounded(), y: (height * 0.4).rounded())
      for x in [6, width / 2, width - 6] as [CGFloat] {
        for y in [6, height / 2, height - 6] as [CGFloat]
        where x != width / 2 || y != height / 2 {
          try await editor.drag(from: CGPoint(x: x, y: y), to: end)
          // The pointer moves in points, so a pixel can fall between two of them.
          try await user.checkCrop(
            width: abs(x - end.x), height: abs(y - end.y), within: 2, in: editor)
          try await user.click("Reset", in: editor)
        }
      }
      user.capturesToLose = 1
    },

    Scenario("Finish a crop, and cancel one with the button and with Escape") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 400, y: 280))
      try await editor.click(at: CGPoint(x: 200, y: 200), times: 2)

      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 260, y: 220))
      try await user.click("Cancel", in: editor)
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 100, y: 180), to: CGPoint(x: 50, y: 180))
      await user.press(.escape)

      // The first session was one step, and the others left none.
      try await user.click("Undo", in: editor)
      try await editor.choose("Crop")
      try await user.checkCrop(
        width: CGFloat(picture.width), height: CGFloat(picture.height), in: editor)
      try await user.click("Cancel", in: editor)
      try await user.click("Redo", in: editor)
      await user.pressCommand("s")
      let crop = CGRect(x: 100, y: 80, width: 300, height: 200)
      try check(await user.savedPicture(), is: picture.cropped(to: crop), "the file")
    },

    Scenario("Crop to an exact size with a ratio, and save without applying") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Crop")
      try await user.click("Proportions", in: editor)
      try await user.click("3:2", in: editor)
      try await user.click("Width", in: editor)
      await user.type("330")
      await user.press(.enter)
      try await user.checkCrop(width: 330, height: 220, in: editor)

      try await user.click("Height", in: editor)
      await user.type("9999")
      await user.press(.enter)
      _ = try await user.control(
        "Only numbers, 1 to \(picture.height)", in: editor.window)
      await user.press(.escape)
      try await user.checkCrop(width: 330, height: 220, in: editor)

      try await user.click("Swap width and height", in: editor)
      try await user.checkCrop(width: 220, height: 330, in: editor)
      try await user.click("Height", in: editor)
      await user.type("150")
      await user.pressCommand("s")
      let crop = CGRect(
        x: picture.width / 2 - 50, y: picture.height / 2 - 75, width: 100, height: 150)
      try check(await user.savedPicture(), is: picture.cropped(to: crop), "the file")
    },

    Scenario("Every way out counts a crop size that is still being typed") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      func typeWidth(_ width: Int) async throws -> Picture {
        try await editor.choose("Crop")
        try await user.click("Width", in: editor)
        await user.type("\(width)")
        let crop = CGRect(
          x: (picture.width - width) / 2, y: 0, width: width, height: picture.height)
        return picture.cropped(to: crop)
      }

      var wanted = try await typeWidth(500)
      try await user.click("Copy", in: editor)
      try check(await user.copiedPicture(), is: wanted, "the copied image")

      wanted = try await typeWidth(400)
      try await user.dragOut("Edited image", of: editor.window)
      try check(user.mac.drops.pictures.first, is: wanted, "the dropped file")

      wanted = try await typeWidth(300)
      try await user.click("Pin on the screen", in: editor)
      let pin = try await user.window("Pin")
      try await user.hover(over: "Pinned capture", in: pin)
      try await user.click("Pin Options", in: pin, choosing: "Save")
      try check(await user.savedPicture(), is: wanted, "the image of the Pin")

      wanted = try await typeWidth(200)
      await user.clickAnotherApp()
      try await user.click("Save", in: user.thumbnail())
      try check(await user.savedPicture(number: 2), is: wanted, "the file from the Thumbnail")
    },

    Scenario("The Crop button ends the crop and gives the tool from before back") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Rectangle")
      try await editor.choose("Crop")
      try await user.click("Width", in: editor)
      await user.type("\(picture.width - 100)")
      try await editor.choose("Crop")
      let (start, end) = (CGPoint(x: 100, y: 80), CGPoint(x: 420, y: 300))
      try await editor.drag(from: start, to: end)
      try await user.click("Save", in: editor)
      let rectangle = RectangleAnnotation(
        box: CGRect(x: 100, y: 80, width: 320, height: 220),
        style: user.style(of: RectangleAnnotation.self, on: picture))
      let crop = CGRect(x: 50, y: 0, width: picture.width - 100, height: picture.height)
      try check(
        await user.savedPicture(), is: try await picture.with([rectangle]).cropped(to: crop),
        "the file")
    },

    Scenario("Move and resize a crop with the arrow keys") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 400, y: 280))
      await user.press(.right)
      await user.press(.down, .shift)
      await user.press(.left, .option)
      await user.press(.enter)
      try await user.click("Save", in: editor)
      let crop = CGRect(x: 101, y: 90, width: 299, height: 200)
      try check(await user.savedPicture(), is: picture.cropped(to: crop), "the file")
    },

    Scenario("A crop snaps to the edge of the image, but not with ⌘") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Crop")
      let (width, height) = (CGFloat(picture.width), CGFloat(picture.height))
      let end = CGPoint(x: width - 4, y: height - 4)
      user.modifiers = .command
      try await editor.drag(from: CGPoint(x: 100, y: 80), to: end)
      try await user.checkCrop(width: width - 104, height: height - 84, in: editor)
      user.modifiers = []
      try await user.click("Reset", in: editor)
      try await editor.drag(from: CGPoint(x: 100, y: 80), to: end)
      try await user.click("Apply", in: editor)
      try await user.click("Save", in: editor)
      let crop = CGRect(x: 100, y: 80, width: width - 100, height: height - 80)
      try check(await user.savedPicture(), is: picture.cropped(to: crop), "the file")
    },

    Scenario("What a crop hides cannot be deleted") { user in
      let picture = try await user.captureArea()
      let editor = try await user.edit()
      try await editor.choose("Rectangle")
      try await editor.drag(from: CGPoint(x: 410, y: 100), to: CGPoint(x: 500, y: 200))
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 400, y: 280))
      try await user.click("Apply", in: editor)
      try await editor.choose("Select")
      try await editor.click(at: CGPoint(x: 410, y: 150))
      await user.press(.delete)
      try await editor.choose("Crop")
      try await user.click("Reset", in: editor)
      try await user.click("Apply", in: editor)
      try await user.click("Save", in: editor)
      let saved = try await user.savedPicture()
      try check(saved.difference(from: picture) != nil, "the rectangle is there again")
    },
  ]
}

extension User {
  /// Checks the size that the fields of the crop show, in pixels.
  fileprivate func checkCrop(
    width: CGFloat, height: CGFloat, within error: CGFloat = 0, in editor: EditorPage,
    file: String = #fileID, line: Int = #line
  ) async throws {
    for (name, wanted) in [("Width", width), ("Height", height)] {
      let field = try await control(name, in: editor.window, file: file, line: line)
      let value = (field.value as? String).flatMap(Double.init) ?? 0
      try check(
        abs(value - wanted) <= error, "\(name) is \(wanted) and not \(value)", file: file,
        line: line)
    }
  }
}
