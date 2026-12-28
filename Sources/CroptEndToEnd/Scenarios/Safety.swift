import AppKit

extension Scenario {
  /// These are about the tests and not about Cropt: that they leave this Mac alone, and that the
  /// quiet mode can do what a scenario may need.
  static let safety = [
    Scenario("A scenario cannot touch what belongs to the person at this Mac") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      // Everything that Cropt does with this Mac, in one go.
      _ = try await user.captureArea()
      try await user.click("Copy", in: user.thumbnail())
      try await user.click("Save", in: user.thumbnail())
      _ = try await user.savedPicture()
      let editor = try await user.edit()
      try check(editor.window.isKeyWindow, "the Editor has the keyboard of the test")
      try user.checkRealMac()

      try check(NSPasteboard.general.name != .general, "the clipboard is that of the test")
      try check(RealMac.now.copiesOfCropt, is: RealMac.atStart.copiesOfCropt, "running Cropt")
      if ProcessInfo.processInfo.environment["CI"] != nil {
        // On the Mac of a developer, that is the developer. And if this went wrong there, it would
        // empty the clipboard.
        try check(RealMac.now.front == RealMac.atStart.front, "the same app is in front")
        try check(user.mac.clipboard.refusesRealWrites(), "Cropt cannot write to the clipboard")
      }

      // And what Cropt could do by mistake, macOS refuses.
      let home = FileManager.default.homeDirectoryForCurrentUser
      for folder in ["", "Desktop", "Library/Preferences"] {
        let file = home.appending(path: folder).appending(component: "cropt-e2e-\(UUID())")
        try checkRefused("a file in “~/\(folder)”") { try Data().write(to: file) }
      }
      try check(kill(getppid(), 0) == -1 && errno == EPERM, "another program cannot be stopped")
      let name = "cropt-e2e-\(UUID())"
      UserDefaults.standard.set(true, forKey: name)
      let isWritten = CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
      UserDefaults.standard.removeObject(forKey: name)
      try check(!isWritten, "macOS refuses a change of the settings")
    },

    Scenario("Hover, menus, popovers, sliders and typing work in SwiftUI views") { user in
      let (window, model) = Playground.open()

      try await user.hover(over: "Hover here", in: window)
      try await user.wait(for: "the hover") { model.isHovered }
      try await user.hover(over: "Open", in: window)
      try await user.wait(for: "the end of the hover") { !model.isHovered }

      try await user.click("Kinds", in: window, choosing: "Second")
      try check(model.chosen, is: "Second", "the choice in the menu")

      try await user.click("Open", in: window)
      let popover = try await Playground.popover(of: window, user)
      try await user.click("Inside", in: popover)
      try check(model.isInsideClicked, "a click in the popover arrives")
      try user.checkRealMac()
      await user.press(.escape)
      try await user.wait(for: "the popover to close") { !popover.isVisible }

      let slider = try await user.control("Amount", in: window)
      await user.drag(
        from: slider.center, to: CGPoint(x: slider.frame.maxX + 20, y: slider.center.y), in: window)
      try check(model.amount, is: 1, "the slider")

      try await user.click("Name", in: window)
      await user.type("Olá")
      try check(model.text, is: "Olá", "the text")
      window.close()
    },
  ]

  private static func checkRefused(_ what: String, _ body: () throws -> Void) throws {
    do {
      try body()
    } catch CocoaError.fileWriteNoPermission {
      return
    }
    throw Failure("macOS allowed \(what), so a scenario could change something of the user")
  }
}
