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
      await user.press(.enter)

      try await user.click("Save", in: editor)
      let saved = try await user.savedPicture()
      let crop = CGRect(x: 6, y: 6, width: 294, height: 244)
      try user.knownFailure(
        "A crop drawn from the corner of the image gives the opposite part", ticket: 311,
        today: "but is \(picture.width - 294) × \(picture.height - 244)"
      ) {
        try check(saved, is: picture.cropped(to: crop), "the file")
      }
    },
  ]
}
