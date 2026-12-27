import AppKit
import CoreGraphics

extension Scenario {
  /// These prove what the quiet mode only imitates: that macOS gives Cropt the keyboard when it
  /// asks, and what happens when another app takes it.
  static let realFocus = [
    Scenario("The Editor takes the keyboard from another app and gives it back", focus: .real) {
      user in
      let other = try RunningAnotherApp()
      defer { other.quit() }
      try await user.wait(for: "another app in front") { other.isInFront }

      let picture = try await user.captureArea()
      try check(other.isInFront, "the other app stays in front during a Capture")

      let editor = try await user.edit()
      try await user.wait(for: "Cropt in front") { NSRunningApplication.current.isActive }

      try other.comeToFront()
      try await user.wait(for: "the other app in front again") {
        other.isInFront && !editor.window.isKeyWindow
      }
      try check(editor.window.isVisible, "the Editor stays on screen behind the other app")

      try await user.chooseFromMenuBar(
        "Show Editor 1 (\(picture.width) × \(picture.height))")
      try await user.wait(for: "the Editor with the keyboard") {
        editor.window.isKeyWindow && NSRunningApplication.current.isActive
      }
      try await user.click("Copy", in: editor)
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      try check(user.mac.clipboard.picture, is: picture, "the copied image")
    },

    Scenario("The first click in a popover counts", focus: .real) { user in
      NSApp.activate(ignoringOtherApps: true)
      let (window, model) = Playground.open()
      try await user.wait(for: "the window with the keyboard") { window.isKeyWindow }
      try await user.click("Open", in: window)
      let popover = try await Playground.popover(of: window, user)
      try await user.click("Inside", in: popover)
      try check(model.isInsideClicked, "a click in the popover arrives")
      window.close()
    },
  ]
}
