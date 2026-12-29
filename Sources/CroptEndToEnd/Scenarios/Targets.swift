import AppKit

@testable import CroptApp
@testable import CroptCore

/// How much work the usual tasks take, and other promises of the design, measured in the app.
extension Scenario {
  static let targets = [
    Scenario("The usual paths take as few steps as the design says") { user in
      user.mac.drops.areAccepted = true
      var counts: [(path: String, count: Int, wanted: Int)] = []
      @MainActor
      func count(
        _ path: String, _ wanted: Int, _ act: @MainActor () async throws -> Void
      ) async throws {
        let before = user.actionCount
        try await act()
        counts.append((path, user.actionCount - before, wanted))
      }
      let from = CGPoint(x: 100, y: 100)
      let to = CGPoint(x: 400, y: 300)

      try await count("Capture, copy, clean", 3) {
        _ = try await user.captureArea()
        try await user.click("Copy", in: user.thumbnail())
        try await user.waitUntilClean()
      }
      try await count("Capture, arrow, copy, clean", 5) {
        _ = try await user.captureArea()
        let editor = try await user.edit()
        try await editor.drag(from: from, to: to)
        try await user.click("Copy", in: editor)
        try await user.waitUntilClean()
      }
      try await count("Capture, crop, save, clean", 7) {
        _ = try await user.captureArea()
        let editor = try await user.edit()
        try await editor.choose("Crop")
        try await editor.drag(from: from, to: to)
        try await user.click("Apply", in: editor)
        try await user.click("Save", in: editor)
        try await user.waitUntilClean()
      }
      try await count("Capture, redact, drop, clean", 6) {
        _ = try await user.captureArea()
        let editor = try await user.edit()
        try await editor.choose("Redaction")
        try await editor.drag(from: from, to: to)
        try await user.dragOut("Edited image", of: editor.window)
        try await user.waitUntilClean()
      }
      try await count("The same, with Redaction remembered", 5) {
        _ = try await user.captureArea()
        let editor = try await user.edit()
        try await editor.drag(from: from, to: to)
        try await user.dragOut("Edited image", of: editor.window)
        try await user.waitUntilClean()
      }

      _ = try await user.captureArea()
      var editor = try await user.edit()
      await user.clickAnotherApp()
      _ = try await user.thumbnail()
      try await count("Back to an Editor after a click outside", 1) {
        try await user.click("Edit", in: user.thumbnail())
        try await user.wait(for: "the Editor") { editor.window.isKeyWindow }
      }
      try await editor.choose("Line")
      try await editor.drag(from: from, to: to)
      try await user.click("Done", in: editor)
      try await count("Change a mark after closing the Editor", 1) {
        editor = try await user.edit()
      }
      try await editor.choose("Select")
      try await editor.click(at: CGPoint(x: 250, y: 200))
      _ = try await user.control("Delete", in: editor.window)
      try await count("Change the colour", 2) {
        try await user.click("Colour", in: editor)
        try await user.click("Blue", in: editor)
      }
      try await count("Crop to an exact size", 4) {
        try await editor.choose("Crop")
        try await user.click("Width", in: editor)
        await user.type("300")
        try await user.click("Height", in: editor)
        await user.type("200")
        try await user.click("Apply", in: editor)
      }
      _ = try await user.control("300 × 200", in: editor.window)
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 200, y: 150), to: CGPoint(x: 260, y: 200))
      try await count("Cancel a crop", 1) { try await user.click("Cancel", in: editor) }
      _ = try await user.control("300 × 200", in: editor.window)
      try await user.click("Done", in: editor)
      try await user.click("Close", in: user.thumbnail())
      try await count("Undo a wrong ×", 1) {
        try await user.click("Undo", in: user.receipt())
        _ = try await user.thumbnail()
      }
      user.capturesToLose = 1

      Evidence.save(
        counts.map { "\($0.path): \($0.count), wanted \($0.wanted)" }.joined(separator: "\n"),
        as: "steps")
      for (path, count, wanted) in counts { try check(count, is: wanted, path) }
    },

    Scenario("Nothing makes an Editor or a Capture vanish without a way back") { user in
      user.capturesToLose = 2
      _ = try await user.captureArea()
      let first = try await user.edit()
      try await first.drag(from: CGPoint(x: 60, y: 60), to: CGPoint(x: 300, y: 200))

      // Every way to lose sight of it that needs no second display and no Space.
      await user.clickAnotherApp()
      _ = try await user.thumbnail()
      try await user.click("Edit", in: user.thumbnail())
      try await user.chooseFromMenuBar("Settings…")
      _ = try await user.thumbnail()
      await user.pressCommand("w")
      try await user.wait(for: "the Editor") { first.window.isKeyWindow }
      try await user.wait(for: "the Thumbnail to hide") { user.thumbnails.isEmpty }
      _ = try await user.captureArea()
      _ = try await user.edit()
      try await user.wait(for: "the Thumbnail of the first Editor") { user.thumbnails.count == 1 }
      await user.pressCommand("w")
      try check(user.mac.questions.current == nil, "closing asks nothing")
      try await user.wait(for: "both Thumbnails") {
        user.thumbnails.count == (first.window.isKeyWindow ? 1 : 2)
      }

      // One click on × can be taken back, on a Thumbnail and on the last Pin of a Capture.
      if first.window.isKeyWindow { await user.pressCommand("w") }
      try await user.wait(for: "both Thumbnails") { user.thumbnails.count == 2 }
      let newest = try await user.find("a Thumbnail") { user.thumbnails.last }
      user.leavePointer()
      try await user.wait(for: "the Thumbnails to make room for each other") {
        !user.thumbnails[0].frame.intersects(user.thumbnails[1].frame)
      }
      try await user.click("Pin", in: newest)
      try await user.click("Close", in: newest)
      let pin = try await user.window("Pin")
      try await user.hover(over: "Pinned capture", in: pin)
      try await user.click("Close Pin", in: pin)
      try await user.click("Undo", in: user.receipt())
      try await user.wait(for: "both Thumbnails or a Pin") { user.thumbnails.count == 2 }
    },

    Scenario("Copy and Save confirm what they did, in the Thumbnail and in the Editor") { user in
      for title in ["Copy", "Save"] {
        for isInEditor in [false, true] {
          _ = try await user.captureArea()
          if isInEditor {
            try await user.click(title, in: user.edit())
          } else {
            try await user.click(title, in: user.thumbnail())
          }
          _ = try await user.control(
            title == "Copy" ? "Copied" : "Saved", in: user.receipt())
          try await user.waitUntilClean()
        }
      }
    },

    Scenario("A small image fills half of the canvas, and a crop can be finished in view") { user in
      user.capturesToLose = 1
      let scale = user.mac.screen.scale
      _ = try await user.captureArea(
        CGRect(x: 100, y: 100, width: 360 / scale, height: 160 / scale))
      let editor = try await user.edit()
      let place = editor.place(of: .zero).y - editor.place(of: CGPoint(x: 0, y: 160)).y
      let visible = try find(editor.canvas.enclosingScrollView, "scroll view").frame.height
      let share = place / visible
      Evidence.save("image \(place) pt of \(visible) pt: \(share)", as: "share")
      // Without a Retina display 300% would be too wide for this window, so 200% is all it gets.
      let wanted = scale == 1 ? 0.4 : 0.5
      try check(share >= wanted, "the image takes \(share) of the height")

      try await editor.choose("Crop")
      for name in ["Apply", "Crop"] { _ = try await user.control(name, in: editor.window) }
      try await editor.drag(from: CGPoint(x: 60, y: 40), to: CGPoint(x: 200, y: 120))
      try await user.click("Apply", in: editor)
      _ = try await user.control("140 × 80", in: editor.window)
    },

    Scenario("The head of a new arrow is easy to see on every image", showing: .light) { user in
      user.capturesToLose = 3
      let sizes = [(360, 160), (1900, 1100), (3456, 2000)]
      // Without a Retina display an image has fewer pixels for the same place on the screen, and
      // so has its arrow.
      let wanted: ClosedRange<CGFloat> = user.mac.screen.scale == 1 ? 10...36 : 18...36
      var heads: [CGFloat] = []
      for (index, (width, height)) in sizes.enumerated() {
        try await user.captureWindow(showing: Picture.ofPlaces(width: width, height: height))
        try await user.wait(for: "the Thumbnail") { user.thumbnails.count == index + 1 }
        let editor = try await user.edit()
        try await editor.choose("Arrow")
        let picture = try find(Picture.ofPlaces(width: width, height: height), "picture")
        let thickness = user.style(of: ArrowAnnotation.self, on: picture).thickness
        let onePixel = editor.place(of: CGPoint(x: 1, y: 0)).x - editor.place(of: .zero).x
        let head = 3.1 * thickness * onePixel
        heads.append(head)
        await user.pressCommand("w")
        try await user.wait(for: "the Thumbnail") { user.thumbnails.count == index + 1 }
      }
      Evidence.save("\(heads) pt", as: "heads")
      try check(heads.allSatisfy(wanted.contains), "heads of \(wanted) pt: \(heads)")
    },

    Scenario("Pictures of huge images", showing: .light) { user in
      user.capturesToLose = 1
      _ = try await user.captureArea(CGRect(origin: .zero, size: ExampleScreen.size))
      try await user.checkPicture(of: user.thumbnail(), as: "thumbnail/huge")
      var editor = try await user.edit()
      try await user.checkPicture(of: editor.window, as: "editor/huge")
      await user.pressCommand("w")
      _ = try await user.thumbnail()

      let clock = ContinuousClock()
      var times: [String] = []
      @MainActor
      func measure(_ name: String, _ act: @MainActor () async throws -> Void) async rethrows {
        let start = clock.now
        try await act()
        times.append("\(name): \(clock.now - start)")
      }
      try await user.captureWindow(showing: ExampleScreen.longPage(width: 1000, height: 64_000))
      try await user.wait(for: "the Thumbnail") { user.thumbnails.count == 2 }
      let thumbnail = try await user.find("a Thumbnail") { user.thumbnails.last }
      try await user.checkPicture(of: thumbnail, as: "thumbnail/endless")
      try await measure("Open") {
        editor = try await user.edit()
        editor.window.displayIfNeeded()
      }
      try await user.checkPicture(of: editor.window, as: "editor/endless")
      let scrollView = try find(editor.canvas.enclosingScrollView, "scroll view")
      try check(
        scrollView.contentSize.height, is: scrollView.frame.height,
        "the height without a scroll bar below")
      for zoom in [0.02, 0.1, 0.5, 1, 2, 8] as [CGFloat] {
        editor.canvas.setZoom(zoom, around: .zero)
        let canvas = editor.canvas
        guard let image = canvas.bitmapImageRepForCachingDisplay(in: canvas.visibleRect) else {
          throw Failure("macOS cannot draw the canvas")
        }
        await measure("Draw at \(zoom)") {
          canvas.cacheDisplay(in: canvas.visibleRect, to: image)
        }
      }
      try await editor.drag(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 60, y: 60))
      try user.mac.settings.set(.closesAfterExport, to: false)
      try await measure("Copy") {
        try await user.click("Copy", in: editor)
        try await user.wait(for: "the image") {
          user.mac.clipboard.pasteboard.types?.contains(.png) == true
        }
      }
      try await user.hover(over: "Edited image", in: editor.window)
      try await user.waitUntilBackgroundRests()
      user.mac.drops.areAccepted = false
      try await user.dragOut("Edited image", of: editor.window)
      times.append("Start a prepared drag: \(user.mac.drops.secondsToStart) s")
      Evidence.save(times.joined(separator: "\n"), as: "times")
    },

    Scenario("Pictures of a copy and a save that fail", showing: .light) { user in
      user.capturesToLose = 1
      _ = try await user.captureArea(ExampleScreen.light.page)
      let thumbnail = try await user.thumbnail()
      // The clipboard refuses, then the disk.
      user.mac.clipboard.refusesImages = true
      try await user.click("Copy", in: thumbnail)
      try await user.answer("Cropt could not copy the capture", .no)
      user.leavePointer()
      try await user.checkPicture(of: thumbnail, as: "thumbnail/rest")

      user.mac.folder.failure = .failed
      try await user.click("Save", in: thumbnail)
      try await user.answer("Cropt could not save the capture", .no)
      user.leavePointer()
      try await user.checkPicture(of: thumbnail, as: "thumbnail/rest")
      user.mac.folder.failure = nil

      // macOS draws the message, so there is no reference for it.
      for (name, message) in [
        ("copy", AppMessage.copyFailed(.thumbnail(.init(number: 1)))),
        ("save", .saveFailed(.board)),
        ("unreadable", .unreadableImages(["a.txt", "b.txt"], others: 1)),
        ("too large", .boardTooLarge), ("quit", .quittingLoses(captures: 2, board: true)),
        ("quit board", .quittingLoses(captures: 0, board: true)),
      ] {
        let alert = MessageWindow.alert(for: message)
        alert.window.appearance = NSAppearance(named: .aqua)
        alert.layout()
        user.keepPicture(of: alert.window, as: "message-\(name)")
      }

      let editor = try await user.edit()
      try await user.click("Copy", in: editor)
      try await user.answer("Cropt could not copy the capture", .no)
      user.leavePointer()
      try await user.checkPicture(of: editor.window, as: "editor/idle")
      user.mac.clipboard.refusesImages = false
    },
  ]
}

extension User {
  /// Captures a window that is as large as `picture`, larger than the screen if need be.
  fileprivate func captureWindow(showing picture: Picture?) async throws {
    mac.screen.windowPicture = picture
    let frame = ExampleScreen.light.page
    mac.screen.windows = [
      ScreenWindow(id: 7, frame: frame, layer: 0, opacity: 1, isCropt: false)
    ]
    try await chooseFromMenuBar("Capture Window")
    let panel = try await selectionPanel()
    await click(at: place(CGPoint(x: frame.midX, y: frame.midY)), in: panel)
  }

  /// Waits until nothing of Cropt is on screen any more.
  fileprivate func waitUntilClean() async throws {
    _ = try await receipt()
    leavePointer()
    try await letTimePass(.seconds(7))
    try await wait(for: "the screen to be clean") { windows.isEmpty }
  }

  fileprivate func leavePointer() {
    guard let window = windows.first else { return }
    movePointer(
      to: CGPoint(x: QuietMac.screenFrame.midX, y: QuietMac.screenFrame.maxY - 2), in: window)
  }
}
