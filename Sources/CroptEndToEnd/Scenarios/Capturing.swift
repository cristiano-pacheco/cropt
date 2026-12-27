import CoreGraphics
import CroptCore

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
