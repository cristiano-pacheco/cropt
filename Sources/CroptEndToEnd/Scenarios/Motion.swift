import AppKit

@testable import CroptApp
@testable import CroptCore

/// "Motion" in `docs/design/design.md`, looked at frame by frame.
extension Scenario {
  static let motion = [motion(isReduced: false), motion(isReduced: true)]

  private static func motion(isReduced: Bool) -> Scenario {
    let name = isReduced ? "With Reduce Motion things only fade" : "Things move as the design says"
    return Scenario(name) { user in
      let answer: @convention(block) (AnyObject) -> Bool = { _ in isReduced }
      MethodReplacement.replace(
        "accessibilityDisplayShouldReduceMotion", of: NSWorkspace.self, with: answer)
      user.capturesToLose = 2
      let film = Film()
      func fade(_ seconds: Double) -> Double { isReduced ? min(seconds, 0.1) : seconds }

      let appearing = try await film.record { _ = try await user.captureArea() }
      try appearing.check(
        "the Thumbnail appears", opacity: (0, 1), travel: isReduced ? 0 : Motion.thumbnailTravel,
        seconds: fade(0.18))

      let thumbnail = try await user.thumbnail()
      let hovering = try await film.record { try await user.hover(over: "Copy", in: thumbnail) }
      try hovering.check("the actions appear", layer: (0, 1), seconds: fade(0.12))
      let leaving = try await film.record {
        user.movePointer(to: CGPoint(x: 900, y: 800), in: thumbnail)
      }
      try leaving.check("the actions leave", layer: (1, 0), seconds: fade(0.1))

      _ = try await user.captureArea()
      _ = try await user.captureArea()
      let newest = try await user.find("a Thumbnail") { user.thumbnails.last }
      let closing = try await film.record { try await user.click("Close", in: newest) }
      try closing.check("the Receipt appears", opacity: (0, 1), travel: 0, seconds: fade(0.16))

      try await user.letTimePass(.seconds(7))
      _ = try await user.captureArea()
      let above = try await user.find("a Thumbnail") {
        user.thumbnails.max { $0.frame.minY < $1.frame.minY }
      }
      let lowest = try await user.find("a Thumbnail") {
        user.thumbnails.min { $0.frame.minY < $1.frame.minY }
      }
      try await user.click("Close", in: lowest)
      user.movePointer(to: CGPoint(x: 900, y: 800), in: above)
      let start = above.frame.minY
      let moving = try await film.record { try await user.letTimePass(.seconds(7)) }
      let places = moving.places(of: above)
      try check(above.frame.minY < start, "the stack closed the gap")
      let between = Set(places).subtracting([start, above.frame.minY])
      if isReduced {
        try check(between.isEmpty, "the stack closes the gap without a movement: \(places)")
      } else {
        try check(between.count > 3, "the stack closes the gap in steps: \(places)")
        try check(places == places.sorted(by: >), "it never goes back: \(places)")
      }

      let editor = try await user.edit()
      try await editor.choose("Crop")
      try await editor.drag(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 400, y: 280))
      let apply = try await user.control("Apply", in: editor.window)
      user.press(at: apply.center, in: editor.window)
      user.release()
      await user.settle()
      let zoom = editor.canvas.layer?.animation(forKey: "zoom") as? CABasicAnimation
      if isReduced {
        try check(zoom == nil, "the image takes its new size at once")
      } else {
        try check(zoom?.duration ?? 0, is: 0.2, "the length of the zoom")
      }
    }
  }
}

/// What the floating windows of Cropt look like, many times in a second.
@MainActor
private final class Film {
  struct Frame {
    let seconds: Double
    let window: ObjectIdentifier
    let opacity: CGFloat
    let place: CGRect
    /// How much of the actions over a Thumbnail is visible.
    let layer: CGFloat?
  }

  struct Shot {
    let frames: [Frame]

    /// The frames of the window that changed, up to the last change.
    private func change(_ value: (Frame) -> CGFloat?, from first: CGFloat, to last: CGFloat)
      -> [Frame]?
    {
      for window in Set(frames.map(\.window)) {
        let own = frames.filter { $0.window == window }
        guard let start = own.firstIndex(where: { (value($0) ?? -1) != first }),
          let end = own.firstIndex(where: { value($0) == last }), start <= end,
          let before = own.first.flatMap(value), abs(before - first) < 0.5
        else { continue }
        return Array(own[max(0, start - 1)...end])
      }
      return nil
    }

    func check(
      _ what: String, opacity: (CGFloat, CGFloat)? = nil, layer: (CGFloat, CGFloat)? = nil,
      travel: CGFloat = 0, seconds: Double
    ) throws {
      let value: (Frame) -> CGFloat? = opacity == nil ? { $0.layer } : { $0.opacity }
      let (first, last) = opacity ?? layer ?? (0, 1)
      guard let part = change(value, from: first, to: last), let start = part.first,
        let end = part.last
      else { throw Failure("\(what): nothing faded from \(first) to \(last)") }
      let values = part.compactMap(value)
      let took = end.seconds - start.seconds
      // A busy Mac shows fewer frames and the last one later.
      guard took > seconds * 0.5, took < seconds + 0.2 else {
        throw Failure("\(what) in \(took) s instead of \(seconds) s")
      }
      guard values == (first < last ? values.sorted() : values.sorted(by: >)) else {
        throw Failure("\(what), but not evenly: \(values)")
      }
      let distance = abs(end.place.minY - start.place.minY)
      guard abs(distance - travel) < 1.5 else {
        throw Failure("\(what) and moves \(distance) pt instead of \(travel) pt")
      }
    }

    func places(of window: NSWindow) -> [CGFloat] {
      frames.filter { $0.window == ObjectIdentifier(window) }.map(\.place.minY)
    }
  }

  private(set) var story = ""

  func record(_ act: @MainActor () async throws -> Void) async throws -> Shot {
    // What the last action started has to be over.
    try await Task.sleep(for: .milliseconds(300))
    var frames: [Frame] = []
    let start = ProcessInfo.processInfo.systemUptime
    let camera = Task { @MainActor in
      while !Task.isCancelled {
        for window in NSApp.windows where window is FloatingPanel && window.isVisible {
          let layer = window.allViews.first { $0 is ThumbnailActionsView }
          frames.append(
            Frame(
              seconds: ProcessInfo.processInfo.systemUptime - start,
              window: ObjectIdentifier(window), opacity: window.alphaValue, place: window.frame,
              layer: layer.map {
                CGFloat($0.layer?.presentation()?.opacity ?? Float($0.alphaValue))
              }))
        }
        try? await Task.sleep(for: .milliseconds(5))
      }
    }
    try await act()
    try await Task.sleep(for: .milliseconds(450))
    camera.cancel()
    story += "--\n"
    var last: [ObjectIdentifier: String] = [:]
    for frame in frames {
      let line = "opacity \(frame.opacity) y \(frame.place.minY) actions \(frame.layer ?? -1)"
      if last[frame.window] != line {
        story += "\(Int(frame.seconds * 1000)) ms #\(frame.window.hashValue % 1000) \(line)\n"
      }
      last[frame.window] = line
    }
    Evidence.save(story, as: "frames")
    return Shot(frames: frames)
  }
}
