import CoreGraphics
import CroptCore

@testable import CroptApp

extension Scenario {
  static let capturing = [
    Scenario("Capture an area and copy it") { user in
      let picture = try await user.captureArea()
      try check(user.mac.sounds.captures, is: 1, "the number of sounds")

      try await user.click("Copy", in: user.thumbnail())
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      try check(user.mac.clipboard.picture, is: picture, "the copied image")
    },

    Scenario("Start a Capture with a shortcut and cancel it with Escape") { user in
      user.capturesToLose = 1
      let optionShift4 = KeyCombination(keyCode: 21, modifiers: [.option, .shift])
      try await user.pressShortcut(optionShift4)
      _ = try await user.selectionPanel()
      await user.press(.escape)
      try check(user.windows.isEmpty, "nothing is left on screen after Escape")

      try await user.pressShortcut(optionShift4)
      try await user.selectArea(User.usualArea)
      _ = try await user.thumbnail()
    },

    Scenario("Move the area with Space and keep a square with ⇧") { user in
      try await user.chooseFromMenuBar("Capture Area")
      let panel = try await user.selectionPanel()
      user.press(at: user.place(CGPoint(x: 200, y: 150)), in: panel)
      user.move(to: user.place(CGPoint(x: 400, y: 250)))
      await user.holdSpace(true)
      user.move(to: user.place(CGPoint(x: 500, y: 300)))
      await user.holdSpace(false)
      user.modifiers = .shift
      user.move(to: user.place(CGPoint(x: 540, y: 300)))
      user.release()
      user.modifiers = []
      await user.settle()

      try await user.click("Copy", in: user.thumbnail())
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      let square = CGRect(x: 300, y: 200, width: 240, height: 240)
      try check(
        user.mac.clipboard.picture, is: user.mac.screen.picture(at: square), "the copied image")
    },

    Scenario("The first three selections say how to select") { user in
      let hint = "Drag to capture – Esc to cancel"
      for number in 1...4 {
        try await user.chooseFromMenuBar("Capture Area")
        let panel = try await user.selectionPanel()
        try check(
          panel.controls.contains { $0.isCalled(hint) }, is: number < 4,
          "whether selection \(number) has the hint")
        user.press(at: user.place(CGPoint(x: 200, y: 150)), in: panel)
        user.move(to: user.place(CGPoint(x: 400, y: 250)))
        await user.settle()
        try check(
          !panel.controls.contains { $0.isCalled(hint) }, "the hint leaves when the drag starts")
        await user.press(.escape)
        user.release()
        await user.settle()
      }
    },

    Scenario("No Capture has the selection or its hint in it") { user in
      for freezes in [false, true] {
        try user.mac.settings.set(.freezesScreen, to: freezes)
        var captures = 0
        var windows: [String] = []
        user.mac.screen.willCapture = {
          captures += 1
          windows += user.windows.filter { $0 is SelectionPanel }.map(\.title)
        }
        _ = try await user.captureArea()
        user.mac.screen.willCapture = nil
        try check(captures, is: 1, "the number of images taken")
        try check(windows.count, is: 0, "the number of selection panels on screen at that moment")
      }
      user.capturesToLose = 2
    },

    Scenario("The menu bar menu has groups and symbols") { user in
      try check(user.mac.menuBar.titles.filter(\.isEmpty).count, is: 3, "the number of lines")
      let items = user.mac.menuBar.menu?.items.filter { !$0.isSeparatorItem } ?? []
      try check(items.count, is: 7, "the number of items")
      for item in items { try check(item.image != nil, "“\(item.title)” has a symbol") }
    },

    Scenario("Capture a window") { user in
      let frame = CGRect(x: 300, y: 200, width: 500, height: 320)
      user.mac.screen.windows = [
        ScreenWindow(id: 7, frame: frame, layer: 0, opacity: 1, isCropt: false)
      ]
      try await user.chooseFromMenuBar("Capture Window")
      let panel = try await user.selectionPanel()
      await user.click(at: user.place(CGPoint(x: 100, y: 100)), in: panel)
      try check(panel.isVisible, "a click beside the window chooses nothing")
      await user.click(at: user.place(CGPoint(x: 350, y: 250)), in: panel)

      try await user.click("Copy", in: user.thumbnail())
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      try check(
        user.mac.clipboard.picture, is: user.mac.screen.picture(at: frame), "the copied image")
    },

    Scenario("Capture with the Self-Timer") { user in
      user.capturesToLose = 1
      try await user.chooseFromMenuBar("Capture Area with Self-Timer")
      try await user.selectArea(User.usualArea)
      let timer = try await user.window("Self-Timer")
      let cancel = try await user.control("Cancel the Self-Timer", in: timer)
      try check(cancel.value as? String, is: "5 seconds left", "the Self-Timer")
      try await user.letTimePass(.seconds(2))
      try check(user.thumbnails.isEmpty, "nothing is captured before the time is over")
      let later = try await user.control("Cancel the Self-Timer", in: timer)
      try check(later.value as? String, is: "3 seconds left", "the Self-Timer")
      try await user.letTimePass(.seconds(3))
      _ = try await user.thumbnail()

      try await user.chooseFromMenuBar("Capture Area with Self-Timer")
      try await user.selectArea(User.usualArea)
      _ = try await user.window("Self-Timer")
      try await user.pressShortcut(KeyCombination(keyCode: 53, modifiers: []))
      try await user.letTimePass(.seconds(10))
      try check(user.thumbnails.count, is: 1, "the number of Thumbnails after Escape")
    },
  ]
}
