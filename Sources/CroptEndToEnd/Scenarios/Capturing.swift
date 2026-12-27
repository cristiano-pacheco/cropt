import CoreGraphics

extension Scenario {
  static let capturing = [
    Scenario("Capture an area and copy it") { user in
      let picture = try await user.captureArea()
      try await user.click("Copy", in: user.thumbnail())
      try await user.wait(for: "an image on the clipboard") { user.mac.clipboard.picture != nil }
      try check(user.mac.clipboard.picture, is: picture, "the copied image")
    }
  ]
}
