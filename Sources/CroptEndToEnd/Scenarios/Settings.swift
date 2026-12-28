import AppKit

@testable import CroptCore

extension Scenario {
  static let settings = [
    Scenario("Change the settings, and the next Capture follows them") { user in
      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.window("General")
      try await user.click("Play a sound after each capture", in: settings)
      try await user.click("Screenshots", in: settings)
      try await user.click("JPG", in: user.window("Screenshots"))
      try await user.click("Quick Access", in: settings)
      try await user.click(
        "Corner of the screen", in: user.window("Quick Access"),
        choosing: ScreenCorner.topRight.title)
      await user.pressCommand("w")
      try await user.wait(for: "the settings to close") { user.windows.isEmpty }

      _ = try await user.captureArea()
      let thumbnail = try await user.thumbnail()
      try check(user.mac.sounds.captures, is: 0, "the number of sounds")
      try check(thumbnail.frame.midX > 720 && thumbnail.frame.midY > 450, "it is at the top right")
      try await user.click("Save", in: thumbnail)
      _ = try await user.savedPicture()
      try check(user.mac.folder.files.first?.pathExtension, is: "jpg", "the kind of file")
    },

    // On the large screen, where the General tab does not have to scroll.
    Scenario("Copies stay on this Mac until the user offers them", showing: .light) { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      try await user.click("Copy", in: user.thumbnail())
      try check(try await user.copiedPicture(), is: picture, "the copied image")
      try check(user.mac.clipboard.isOfferedToOtherDevices, is: false, "it is offered")

      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.window("General")
      try await user.click("Offer copies to your other Apple devices", in: settings)
      await user.pressCommand("w")
      // The button says "Copied" for a moment.
      try await user.letTimePass(.seconds(2))
      try await user.click("Copy", in: user.thumbnail())
      try await user.wait(for: "a copy for other devices") {
        user.mac.clipboard.isOfferedToOtherDevices == true
      }
      try check(try await user.copiedPicture(), is: picture, "the image copied again")
    },

    Scenario("Hide the icon in the menu bar and bring it back") { user in
      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.window("General")
      try await user.click("Show the icon in the menu bar", in: settings)
      try await user.answer("Hide the Cropt icon?", .yes)
      try await user.wait(for: "the icon to go") { user.mac.menuBar.menu == nil }
      await user.pressCommand("w")
      try await user.wait(for: "the settings to close") { user.windows.isEmpty }

      // Without the icon, this is the only way back.
      await user.openCroptAgain()
      let again = try await user.window("General")
      try await user.click("Show the icon in the menu bar", in: again)
      try await user.wait(for: "the icon") { user.mac.menuBar.menu != nil }
    },

    Scenario("Record another shortcut") { user in
      try await user.chooseFromMenuBar("Settings…")
      let settings = try await user.window("General")
      try await user.click("Shortcuts", in: settings)
      let title = CaptureStart.area.title
      try await user.click("Shortcut for \(title): ⌥⇧4", in: user.window("Shortcuts"))
      _ = try await user.control("Cancel", in: settings)
      // ⌘W would close the window at any other time.
      await user.pressCommand("w")
      try check(settings.isVisible, "the settings are open")
      await user.press(.tab, [.control, .option])
      _ = try await user.control("Shortcut for \(title): ⌃⌥⇥", in: settings)

      try await user.pressShortcut(KeyCombination(keyCode: 48, modifiers: [.control, .option]))
      _ = try await user.selectionPanel()
      await user.press(.escape)
    },

    Scenario("Everything is light with dark text when macOS is dark") { user in
      user.capturesToLose = 2
      _ = try await user.captureArea()
      _ = try await user.edit()
      _ = try await user.captureArea()
      try await user.click("Pin", in: user.thumbnail())
      _ = try await user.window("Pin")
      try await user.chooseFromMenuBar("Settings…")
      _ = try await user.window("General")
      // Settings takes the keyboard from the Editor.
      try await user.wait(for: "the Thumbnail of the Editor") { user.thumbnails.count == 2 }

      let looks = user.windows.map(\.effectiveAppearance) + [NSApp.effectiveAppearance]
      try check(looks.count, is: 6, "the number of windows, and the app itself")
      try check(looks.map(\.name.rawValue), is: looks.map { _ in "NSAppearanceNameAqua" }, "looks")
    },
  ]
}
