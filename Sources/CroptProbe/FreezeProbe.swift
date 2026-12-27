import CoreMedia
import ScreenCaptureKit

/// Measures how long Frozen Screen takes: from the trigger to an image of every display.
///
/// It asks ScreenCaptureKit for the same things as `DisplayScreen` in Cropt. It prints only times
/// and a count. The images are never saved or printed.
@MainActor
enum FreezeProbe {
  private static let rounds = 10

  static func run() async -> ProbeResult {
    guard CGPreflightScreenCaptureAccess() else {
      // Does not ask for it: `capture` does.
      report("screen recording permission: NOT GRANTED, run the capture check first")
      report("freeze: NOT OBSERVED")
      return .notObserved
    }
    do {
      for round in 1...rounds {
        report("round \(round): \(try await measure())")
        // Lets the displays go quiet, as they are when the user presses the shortcut.
        try await Task.sleep(for: .milliseconds(500))
      }
      report("freeze: PASSED")
      return .passed
    } catch {
      report("freeze: FAILED, \(error)")
      return .failed
    }
  }

  /// One Frozen Screen, described in milliseconds since the trigger.
  private static func measure() async throws -> String {
    let trigger = CMClockGetTime(CMClockGetHostTimeClock())
    let content = try await SCShareableContent.excludingDesktopWindows(
      false, onScreenWindowsOnly: false)
    let listed = milliseconds(since: trigger)

    let captures = content.displays.map { display in
      let filter = SCContentFilter(
        display: display, excludingApplications: [], exceptingWindows: [])
      filter.includeMenuBar = true
      return Task { try await capture(filter, since: trigger) }
    }
    var shown: [Int] = []
    for capture in captures {
      if let time = try await capture.value { shown.append(time) }
    }
    let ready = milliseconds(since: trigger)

    let moments = shown.isEmpty ? "macOS did not say" : "\(shown) ms"
    return "\(captures.count) displays, listed at \(listed) ms, all images at \(ready) ms, "
      + "showing the screen at: \(moments)"
  }

  /// Takes one image. Returns the moment it shows, or `nil` when macOS does not say.
  private static func capture(_ filter: SCContentFilter, since trigger: CMTime) async throws
    -> Int?
  {
    let configuration = SCStreamConfiguration()
    let scale = CGFloat(filter.pointPixelScale)
    configuration.width = Int((filter.contentRect.width * scale).rounded())
    configuration.height = Int((filter.contentRect.height * scale).rounded())
    configuration.captureResolution = .best
    configuration.showsCursor = false
    let sample = try await SCScreenshotManager.captureSampleBuffer(
      contentFilter: filter, configuration: configuration)
    let attachments =
      CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
      as? [[SCStreamFrameInfo: Any]]
    guard let ticks = attachments?.first?[.displayTime] as? UInt64 else { return nil }
    let shown = CMClockMakeHostTimeFromSystemUnits(ticks)
    return Int((CMTimeSubtract(shown, trigger).seconds * 1000).rounded())
  }

  private static func milliseconds(since trigger: CMTime) -> Int {
    let now = CMClockGetTime(CMClockGetHostTimeClock())
    return Int((CMTimeSubtract(now, trigger).seconds * 1000).rounded())
  }
}
