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

      try await user.click("Edit", in: user.thumbnail())
      let editor = try await user.editor()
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
    }
  ]
}
