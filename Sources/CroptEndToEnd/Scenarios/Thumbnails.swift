import CoreGraphics
import CroptCore

extension Scenario {
  static let thumbnails = [
    Scenario("Save a Capture twice from a Thumbnail that stays open") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      let thumbnail = try await user.thumbnail()
      try await user.click("Save", in: thumbnail)
      try check(await user.savedPicture(), is: picture, "the saved file")
      try check(user.mac.folder.timesAsked, is: 1, "how often Cropt asked for a folder")
      _ = try await user.control("Saved", in: thumbnail)

      try await user.click("Saved", in: thumbnail)
      try check(await user.savedPicture(number: 2), is: picture, "the second file")
      try check(user.mac.folder.timesAsked, is: 1, "how often Cropt asked for a folder")
    },

    Scenario("Save when the folder is gone") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      try await user.click("Save", in: user.thumbnail())
      _ = try await user.savedPicture()

      user.mac.folder.failure = .unavailable
      try await user.click("Saved", in: user.thumbnail())
      try await user.answer("Cropt can no longer save in “Saved”", .no)
      try check(user.mac.folder.files.count, is: 1, "the number of saved files")

      try await user.click("Saved", in: user.thumbnail())
      let question = "Cropt can no longer save in “Saved”"
      try await user.wait(for: "the question") { user.mac.questions.current?.title == question }
      user.mac.folder.failure = nil
      try await user.answer(question, .yes)
      try check(await user.savedPicture(number: 2), is: picture, "the second file")
      try check(user.mac.folder.timesAsked, is: 2, "how often Cropt asked for a folder")
    },

    Scenario("Drag a Capture from its Thumbnail into another app") { user in
      try user.mac.settings.set(.closesAfterExport, to: false)
      let picture = try await user.captureArea()
      let thumbnail = try await user.thumbnail()
      user.mac.drops.areAccepted = false
      try await user.dragOut("Capture", of: thumbnail)
      try check(user.mac.drops.files.count, is: 0, "the number of files another app took")

      user.mac.drops.areAccepted = true
      try await user.dragOut("Capture", of: thumbnail)
      try check(user.mac.drops.pictures.first, is: picture, "the dropped file")

      // The other app may still read it, so closing the Thumbnail does not delete it.
      try await user.click("Close", in: thumbnail)
      try check(user.thumbnails.isEmpty, "the Thumbnail is gone after Close")
      try check(user.mac.temporaryFiles.count, is: 1, "the number of temporary files")
      try await user.letTimePass(.seconds(599))
      try check(user.mac.temporaryFiles.count, is: 1, "the number of temporary files")
      try await user.letTimePass(.seconds(1))
      try check(user.mac.temporaryFiles.count, is: 0, "the number of temporary files")
    },

    Scenario("Click the picture of a Thumbnail, or drag it by a button") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      let thumbnail = try await user.thumbnail()
      user.keepPicture(of: thumbnail, as: "rest")
      try await user.hover(over: "Copy", in: thumbnail)
      try await user.waitUntilBackgroundRests()
      user.keepPicture(of: thumbnail, as: "hover")
      user.mac.drops.areAccepted = false
      try await user.dragOut("Copy", of: thumbnail)
      try check(user.mac.clipboard.picture == nil, "a drag from Copy does not copy")
      try check(user.editorWindows.isEmpty, "a drag does not edit")

      let beside = CGPoint(x: thumbnail.frame.midX, y: thumbnail.frame.maxY - 20)
      await user.click(at: beside, in: thumbnail)
      try await user.wait(for: "the Editor") { user.editorWindows.count == 1 }
    },

    Scenario("The menu of a Thumbnail saves and closes all") { user in
      for _ in 1...3 { _ = try await user.captureArea() }
      try await user.click("More", in: user.thumbnails[1], choosing: "Close All")
      try await user.wait(for: "the Thumbnails to leave") { user.thumbnails.isEmpty }
      _ = try await user.control("Closed 3", in: user.receipt())
      try await user.click("Undo", in: user.receipt())
      try await user.wait(for: "three Thumbnails") { user.thumbnails.count == 3 }

      let first = user.thumbnails[0]
      user.mac.menus.choice = "Save All"
      await user.click(
        at: CGPoint(x: first.frame.midX, y: first.frame.maxY - 20), in: first, button: .right)
      try await user.wait(for: "three files") { try user.mac.folder.files.count == 3 }
      try await user.wait(for: "the Thumbnails to leave") { user.thumbnails.isEmpty }
    },

    Scenario("A drag from a Thumbnail starts at once") { user in
      // Making a JPG of the whole screen takes a while. It has to be ready before the drag.
      try user.mac.settings.set(.imageFormat, to: .jpg)
      let picture = try await user.captureArea(CGRect(x: 0, y: 0, width: 1440, height: 900))
      let thumbnail = try await user.thumbnail()
      try await user.hover(over: "Capture", in: thumbnail)
      try await user.checkThatDragStartsAtOnce("Capture", of: thumbnail, showing: picture)
    },

    Scenario("Copy and edit from a Pin, and undo closing it") { user in
      let picture = try await user.captureArea()
      try await user.click("Pin", in: user.thumbnail())
      let pin = try await user.window("Pin")
      try await user.click("Close", in: user.thumbnail())
      try await user.hover(over: "Pinned capture", in: pin)
      try await user.click("Copy", in: pin)
      _ = try await user.control("Copied", in: pin)
      user.keepPicture(of: pin, as: "pin")
      try check(user.mac.clipboard.picture, is: picture, "the copied image")

      try await user.click("Pin Options", in: pin, choosing: "Save")
      try check(await user.savedPicture(), is: picture, "the saved file")
      _ = try await user.control("Saved", in: pin)

      try await user.click("Pin Options", in: pin, choosing: "Edit")
      try await user.wait(for: "the Editor") { user.editorWindows.count == 1 }
      await user.pressCommand("w")
      try await user.click("Close", in: user.thumbnail())
      try await user.letTimePass(.seconds(6))

      try await user.hover(over: "Pinned capture", in: pin)
      try await user.click("Pin Options", in: pin, choosing: "Close All Pins")
      try await user.wait(for: "the Pin to close") { !pin.isVisible }
      try await user.click("Undo", in: user.receipt())
      _ = try await user.thumbnail()
    },

    Scenario("A Receipt that is already there changes when more Pins close") { user in
      for _ in 1...2 {
        _ = try await user.captureArea()
        try await user.click("Pin", in: user.thumbnails[user.thumbnails.count - 1])
      }
      try await user.click("Close", in: user.thumbnails[0])
      try await user.letTimePass(.seconds(6))
      try await user.click("Close", in: user.thumbnail())
      _ = try await user.control("Closed", in: user.receipt())

      let pin = try await user.find("a Pin") { user.windows.first { $0.title == "Pin" } }
      try await user.hover(over: "Pinned capture", in: pin)
      try await user.click("Pin Options", in: pin, choosing: "Close All Pins")
      _ = try await user.control("Closed 2", in: user.receipt())
      try await user.click("Undo", in: user.receipt())
      try await user.wait(for: "both Thumbnails") { user.thumbnails.count == 2 }
      user.capturesToLose = 2
    },

    Scenario("Pin a Capture") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      try await user.click("Pin", in: user.thumbnail())
      let pin = try await user.window("Pin")
      try check(pin.frame.size, is: User.usualArea.size, "the size of the Pin")
      try check(
        !pin.controls.contains { $0.isCalled("Close Pin") }, "a Pin has no buttons at rest")

      try await user.hover(over: "Pinned capture", in: pin)
      try await user.click("Pin Options", in: pin, choosing: "60%")
      let frame = pin.frame
      await user.drag(
        from: CGPoint(x: frame.midX, y: frame.midY),
        to: CGPoint(x: frame.midX + 40, y: frame.midY - 30), in: pin)
      try check(pin.frame, is: frame.offsetBy(dx: 40, dy: -30), "the place of the Pin")

      try await user.hover(over: "Pinned capture", in: pin)
      try await user.click("Close Pin", in: pin)
      try check(!pin.isVisible, "the Pin is gone")
      try check(user.thumbnails.count, is: 1, "the number of Thumbnails")
    },

    Scenario("A double click on Close closes one Thumbnail") { user in
      user.capturesToLose = 2
      for _ in 1...3 { _ = try await user.captureArea() }
      try await user.click("Close", in: user.thumbnails[0], times: 2)
      try check(user.thumbnails.count, is: 2, "the number of Thumbnails")
    },
  ]
}
