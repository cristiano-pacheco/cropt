import CoreGraphics

extension Scenario {
  static let quitting = [
    Scenario("Quit at once with nothing to lose") { user in
      try await user.chooseFromMenuBar("Quit Cropt")
      try await user.wait(for: "Cropt to quit") { user.hasQuit }
    },

    Scenario("Quit with a Capture that is nowhere else") { user in
      _ = try await user.captureArea()
      let question = "Quit and lose 1 capture?"
      try await user.chooseFromMenuBar("Quit Cropt")
      try await user.wait(for: "the question") { user.mac.questions.current?.title == question }
      // The user has to answer first.
      try await user.chooseFromMenuBar("Settings…")
      try check(user.windows.count, is: 1, "the number of windows")
      try await user.answer(question, .no)
      try check(!user.hasQuit, "Cropt is still running")
      try check(user.thumbnails.count, is: 1, "the number of Thumbnails")

      // Logging out asks too.
      user.quit()
      try await user.answer(question, .yes)
      try await user.wait(for: "Cropt to quit") { user.hasQuit }
    },

    Scenario("Quit after a drag that nobody took leaves no file") { user in
      _ = try await user.captureArea()
      user.mac.drops.areAccepted = false
      try await user.dragOut("Capture", of: user.thumbnail())
      let files = try user.mac.temporaryFiles
      try check(files.count, is: 1, "the number of temporary files")
      try check(files.allSatisfy { try $0.isExcludedFromBackup }, "backups skip the file")
      try await user.click("Copy", in: user.thumbnail())
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      try await user.chooseFromMenuBar("Quit Cropt")
      try await user.wait(for: "Cropt to quit") { user.hasQuit }
      try check(user.mac.temporaryFiles.count, is: 0, "the number of temporary files")
    },
  ]
}
