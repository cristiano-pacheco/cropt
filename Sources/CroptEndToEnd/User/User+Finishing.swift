import AppKit

extension User {
  /// Ends every scenario: Cropt quits, leaves no file behind and touched nothing of the person at
  /// this Mac.
  func finish() async throws {
    step("quit Cropt")
    if let question = mac.questions.current {
      throw Failure("a question is still open: “\(question.title)”")
    }
    try checkProblems()
    if !hasQuit {
      // The files that other apps took stay for 10 minutes.
      try await letTimePass(.seconds(600))
      quit()
      if capturesToLose > 0 {
        let captures = capturesToLose == 1 ? "1 capture" : "\(capturesToLose) captures"
        try await answer("Quit and lose \(captures)?", .yes)
      }
      try await wait(for: "Cropt to quit, without another question") { hasQuit }
    }
    mac.clipboard.release()
    try check(mac.temporaryFiles.map(\.lastPathComponent), is: [], "the temporary files left")
    try checkRealMac()
  }

  /// Checks what the person at this Mac would notice.
  func checkRealMac() throws {
    switch mac.clipboard.realClipboard {
    case .untouched: break
    case .changedByCropt: throw Failure("Cropt wrote to the clipboard of this Mac")
    case .changedByOthers:
      // On the Mac of a developer, that is the developer. In the CI there is nobody.
      if ProcessInfo.processInfo.environment["CI"] != nil {
        throw Failure("the clipboard of this Mac changed")
      }
    }
    guard QuietMac.isOn else { return }
    if let disturbance = QuietMac.disturbance { throw Failure(disturbance) }
    let hasKeyFocus = NSApp.value(forKey: "_hasKeyFocus") as? Bool ?? false
    if NSRunningApplication.current.isActive || hasKeyFocus {
      throw Failure("the test took the keyboard from the app in front")
    }
    let visible = realWindows.filter { ($0[kCGWindowAlpha] as? Double ?? 1) > 0 }
    guard visible.isEmpty else {
      let list = visible.map { facts in
        let number = facts[kCGWindowNumber] as? Int
        let window = NSApp.windows.first { $0.windowNumber == number }
        return "\(window.map { "\($0)" } ?? "unknown to AppKit") \(facts)"
      }
      throw Failure("the person at this Mac can see: \(list.joined(separator: ", "))")
    }
  }

  /// The windows of this process, as macOS has them.
  private var realWindows: [[CFString: Any]] {
    let all =
      CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[CFString: Any]] ?? []
    return all.filter { $0[kCGWindowOwnerPID] as? pid_t == getpid() }
  }

  /// Keeps a picture of `window` as `name`, to look at with `scripts/e2e.sh --keep`.
  func keepPicture(of window: NSWindow, as name: String) {
    // With the title bar, which has controls too.
    guard let view = unsafe window.contentView?.superview,
      let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)
    else { return }
    view.cacheDisplay(in: view.bounds, to: image)
    if let picture = image.cgImage.flatMap(Picture.init) { Evidence.save([name: picture]) }
  }

  /// Keeps a picture of every window, to look at after a failure.
  func keepWindows() {
    var pictures: [String: Picture] = [:]
    for (index, window) in windows.enumerated() {
      guard let view = window.contentView, view.bounds.width > 0,
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)
      else { continue }
      view.cacheDisplay(in: view.bounds, to: image)
      pictures["window-\(index + 1)"] = image.cgImage.flatMap(Picture.init)
    }
    Evidence.save(pictures)
  }
}
