import AppKit

/// The pictures of Cropt that somebody looked at and approved, in `Tests/Pictures`.
enum References {
  static let folder = URL(filePath: "Tests/Pictures", directoryHint: .isDirectory)
  /// Where a scenario puts new ones. It may not write in the project; the runner moves them.
  static let approvedFolder = "approved"

  static func file(_ name: String, scale: Int) -> String { "\(name)@\(scale)x.png" }
}

/// Which references the person at this Mac accepts as they are drawn now.
struct Approval {
  let names: [String]

  /// `names` are pictures such as `editor/arrow`, or folders such as `editor`. None means all.
  func includes(_ picture: String) -> Bool {
    names.isEmpty || names.contains { $0 == picture || picture.hasPrefix($0 + "/") }
  }
}

extension User {
  /// Compares `window` with the approved picture `name`, such as `editor/arrow`. The scenario goes
  /// on when they differ, and fails at its end with all of them.
  ///
  /// `part` is what to look at, on the screen, when most of the window is in another picture.
  /// `random` is a place on the screen that differs every time. It is black in the picture.
  func checkPicture(
    of window: NSWindow, as name: String, part: CGRect? = nil, random: CGRect? = nil
  ) async throws {
    step("look at \(name)")
    // The rest of a hover, and pictures that are made away from the main thread.
    try await waitUntilBackgroundRests()
    var picture = try await restingDrawing { self.drawing(of: window, part: part) }
    if let random, let drawn = picture {
      let scale = mac.screen.scale
      let area = part ?? window.frame
      let place = CGRect(
        x: (random.minX - area.minX) * scale, y: (area.maxY - random.maxY) * scale,
        width: random.width * scale, height: random.height * scale)
      picture = drawn.covering(place.integral)
    }
    checkPicture(picture, as: name)
  }

  /// Draws until nothing changes any more, because fades take a moment.
  func restingDrawing(_ draw: () -> Picture?) async throws -> Picture? {
    var last = draw()
    for _ in 1...20 {
      try await Task.sleep(for: .milliseconds(40))
      let next = draw()
      if let last, let next, last.difference(from: next) == nil { return next }
      last = next
    }
    return last
  }

  func checkPicture(_ picture: Picture?, as name: String) {
    let scale = Int(mac.screen.scale)
    let file = References.file(name, scale: scale)
    guard let actual = picture else { return pictureProblems.append("\(file) was not drawn") }
    let flat = name.replacing("/", with: "-")
    let wanted = try? Picture(contentsOf: References.folder.appending(path: file))
    let comparison = wanted.map { PictureComparison(actual, with: $0) }
    if let comparison, comparison.difference == nil {
      // For `--keep`. The runner deletes it otherwise.
      Evidence.save([flat: actual])
      return
    }
    if let approval, approval.includes(name) {
      let target = Evidence.folder.appending(path: "\(References.approvedFolder)/\(file)")
      do {
        try FileManager.default.createDirectory(
          at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try actual.write(to: target)
      } catch {
        pictureProblems.append("\(file) could not be written: \(error)")
      }
      return
    }
    var evidence = ["\(flat)-actual": actual]
    evidence["\(flat)-wanted"] = wanted
    evidence["\(flat)-difference"] = comparison?.picture
    Evidence.save(evidence)
    pictureProblems.append(
      "\(file) " + (comparison?.difference ?? "has no approved picture in Tests/Pictures"))
  }

  /// Stops the scenario when a picture was not as approved.
  func checkPictures() throws {
    guard !pictureProblems.isEmpty else { return }
    throw Failure(
      pictureProblems.joined(separator: "\n") + "\nLook at \(Evidence.folder.path()). If it is "
        + "right, run scripts/e2e.sh --approve with the name of the picture.")
  }

  /// `window` as its views draw it, where it is clear over `background` or a plain colour. The
  /// shadow of the window and the glass of macOS are not in it.
  func drawing(
    of window: NSWindow, part: CGRect? = nil, over background: Picture? = nil
  ) -> Picture? {
    let wallpaper = CGColor(srgbRed: 0.84, green: 0.88, blue: 0.94, alpha: 1)
    guard
      let picture = clearDrawing(of: window).flatMap(Picture.init)?.over(wallpaper, and: background)
    else {
      return nil
    }
    guard let part else { return picture }
    let scale = mac.screen.scale
    let rect = CGRect(
      x: (part.minX - window.frame.minX) * scale, y: (window.frame.maxY - part.maxY) * scale,
      width: part.width * scale, height: part.height * scale)
    return picture.cropped(to: rect.intersection(picture.bounds).integral)
  }

  /// `window` as its views draw it, with nothing behind it.
  func clearDrawing(of window: NSWindow) -> CGImage? {
    // With the title bar, which has controls too.
    guard let view = unsafe window.contentView?.superview else { return nil }
    let (size, scale) = (view.bounds.size, mac.screen.scale)
    // In sRGB, so it does not depend on the colours of the display of this Mac.
    guard
      let empty = unsafe NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
        pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let image = empty.retagging(with: .sRGB)
    else { return nil }
    image.size = size
    // It blinks.
    let insertionPoints = window.allViews.filter { $0 is NSTextInsertionIndicator && !$0.isHidden }
    for view in insertionPoints { view.isHidden = true }
    view.cacheDisplay(in: view.bounds, to: image)
    for view in insertionPoints { view.isHidden = false }
    return image.cgImage
  }
}
