import AppKit

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// How fluid the Board is with many large images. Only by name, because it needs a lot of memory
  /// and the numbers depend on what else this Mac does. `--keep` leaves them in `times.txt`.
  static let boardSpeed = [
    Scenario(
      "Speed of zooming, panning and typing with 20 Retina images", showing: .light,
      onlyByName: true
    ) { user in
      // As large as the screen of a 16-inch MacBook Pro.
      guard let picture = Picture.ofPlaces(width: 3456, height: 2234) else {
        throw Failure("there is no image")
      }
      let names = (1...20).map { "\($0).png" }
      for name in names { try user.writeImage(picture, as: name, pixelsPerPoint: 2) }
      let window = try await user.openBoard()
      try await user.addToBoard(names, in: window, count: 20)
      try await user.waitUntilBackgroundRests()
      guard let canvas = window.allViews.lazy.compactMap({ $0 as? BoardCanvas }).first else {
        throw Failure("there is no Board")
      }
      let middle = canvas.convert(CGPoint(x: canvas.bounds.midX, y: canvas.bounds.midY), to: nil)
      let point = window.convertPoint(toScreen: middle)
      let whole = canvas.board.viewport.zoom
      let clock = FrameClock(canvas)
      var report = ["Memory with 20 images: \(Computing.megabytes) MB"]

      @MainActor
      func play(_ name: String, _ step: @escaping @MainActor (Double) -> Gesture) async throws {
        let result = await clock.play(seconds: 2) { time in
          let gesture = step(time)
          if gesture.type == .magnify {
            canvas.magnify(with: gesture)
          } else {
            canvas.scrollWheel(with: gesture)
          }
        }
        report.append("\(name): \(result)")
        Evidence.save(report.joined(separator: "\n"), as: "times")
        try check(result.frames > 60, "\(name) has frames to measure: \(result)")
        try check(result.computing < 1 / 120, "\(name) leaves room for 120 frames: \(result)")
      }

      try await play("Zoom from all images to 200% and back") { time in
        let share = (1 - cos(time * .pi)) / 2
        let gesture = Gesture(.magnify, at: point, in: window)
        gesture.growth = whole * pow(2 / whole, share) / canvas.board.viewport.zoom - 1
        return gesture
      }
      for zoom in [whole, 0.5, 1] {
        canvas.board.zoom(.exactly(zoom))
        canvas.showViewport()
        try await play("Pan at \(Int((zoom * 100).rounded()))%") { time in
          let gesture = Gesture(.scrollWheel, at: point, in: window)
          gesture.distance = CGVector(dx: cos(time * 3) * 25, dy: sin(time * 2) * 8)
          return gesture
        }
      }

      // A letter for each frame is far faster than a person, first on an image, then above all.
      await user.pressCommand("9")
      let first = window.imagesOnBoard[0].frame
      for (name, place) in [
        ("on an image", first.point(0.1, 0.5)),
        ("beside the images", CGPoint(x: first.minX, y: first.maxY + 14)),
      ] {
        await user.type("t")
        await user.click(at: place, in: window)
        await user.type("a")
        guard let view = window.firstResponder as? NSTextView else {
          throw Failure("no text is being written")
        }
        var count = 0
        let result = await clock.play(seconds: 2) { _ in
          count += 1
          let letter = count.isMultiple(of: 12) ? "\n" : "e"
          view.insertText(letter, replacementRange: view.selectedRange())
        }
        report.append("Type \(name): \(result)")
        await user.press(.escape)
        await user.press(.escape)
      }
      report.append("Memory at the end: \(Computing.megabytes) MB")
      Evidence.save(report.joined(separator: "\n"), as: "times")
      user.losesBoard = true
    }
  ]
}

/// Plays a gesture with one step for each frame of the display, and measures the frames.
@MainActor
private final class FrameClock: NSObject {
  struct Result: CustomStringConvertible {
    let frames: Int
    /// Those that came more than half a frame too late.
    let late: Int
    /// The work of the main thread in 95 of 100 frames is less, in seconds.
    let usualWork: Double
    let mostWork: Double
    /// The same as `usualWork` without waiting for other apps, so it can be checked on a busy Mac.
    let computing: Double
    let framesPerSecond: Double

    var description: String {
      let (usual, most) = (Self.milliseconds(usualWork), Self.milliseconds(mostWork))
      return "\(frames) frames, \(Int(framesPerSecond.rounded())) a second, \(late) late, "
        + "main thread \(usual) ms (p95), \(most) ms (most), "
        + "\(Self.milliseconds(computing)) ms of computing (p95)"
    }

    private static func milliseconds(_ seconds: Double) -> String {
      (seconds * 1000).formatted(.number.precision(.fractionLength(2)))
    }
  }

  private let view: NSView
  private var step: (Double) -> Void = { _ in }
  private var start: Double?
  private var last: Double?
  private var intervals: [Double] = []
  private var late = 0
  private var work: [Double] = []
  private var computing: [Double] = []

  init(_ view: NSView) { self.view = view }

  func play(seconds: Double, _ step: @escaping (Double) -> Void) async -> Result {
    self.step = step
    (start, last, late, intervals, work, computing) = (nil, nil, 0, [], [], [])
    let link = view.displayLink(target: self, selector: #selector(frame))
    link.add(to: .main, forMode: .common)
    try? await Task.sleep(for: .seconds(seconds))
    link.invalidate()
    let time = intervals.reduce(0, +)
    return Result(
      frames: work.count, late: late,
      usualWork: Self.usual(work),
      mostWork: work.max() ?? .infinity, computing: Self.usual(computing),
      framesPerSecond: time > 0 ? Double(intervals.count) / time : 0)
  }

  /// What 95 of 100 `times` are below.
  private static func usual(_ times: [Double]) -> Double {
    times.isEmpty ? .infinity : times.sorted()[times.count * 95 / 100]
  }

  @objc private func frame(_ link: CADisplayLink) {
    let begin = CACurrentMediaTime()
    let computed = Computing.mainThreadTime
    let start = start ?? begin
    self.start = start
    step(begin - start)
    // What SwiftUI and Core Animation do for this frame counts too.
    unsafe view.window?.layoutIfNeeded()
    CATransaction.flush()
    work.append(CACurrentMediaTime() - begin)
    computing.append(Computing.mainThreadTime - computed)
    if let last {
      intervals.append(link.timestamp - last)
      if link.timestamp - last > link.duration * 1.5 { late += 1 }
    }
    last = link.timestamp
  }
}
