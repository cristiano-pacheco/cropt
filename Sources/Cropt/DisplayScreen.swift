import AppKit
import CroptCore
import OSLog
import ScreenCaptureKit

/// Captures the real displays with ScreenCaptureKit.
@MainActor
final class DisplayScreen: ScreenCapturing {
  private static let permissionSettings = URL(
    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")

  private static let log = Logger(
    subsystem: "io.github.cristiano-pacheco.cropt", category: "FrozenScreen")

  var hasPermission: Bool {
    CGPreflightScreenCaptureAccess()
  }

  func openPermissionSettings() {
    // Adds Cropt to the list in System Settings, so the user only has to turn it on. The first
    // time, macOS also shows its own question.
    CGRequestScreenCaptureAccess()
    if let settings = Self.permissionSettings {
      // The message the user just read also spells out the path, in case this does not open.
      NSWorkspace.shared.open(settings)
    }
  }

  func image(of display: Display) async throws(ScreenCaptureError) -> CGImage {
    do {
      let (filter, _) = try await filterWithoutCropt(for: display)
      return try await Self.image(filter)
    } catch {
      throw ScreenCaptureError(error)
    }
  }

  func imagesOfAllDisplays() async throws(ScreenCaptureError) -> [Display.ID: CGImage] {
    let start = ContinuousClock.now
    do {
      let content = try await Self.shareableContent()
      let filters = content.displays.map { display in
        (display.displayID, Self.filterWithoutCropt(for: display, in: content).filter)
      }
      guard !filters.isEmpty else { throw ScreenCaptureError.failed }
      // Starts every image before waiting for the first one, so all show nearly the same moment.
      let captures = filters.map { id, filter in (id, Task { try await Self.image(filter) }) }
      // When one fails, the others stop too. Finished ones ignore this.
      defer { for (_, capture) in captures { capture.cancel() } }
      var images: [Display.ID: CGImage] = [:]
      for (id, capture) in captures { images[id] = try await capture.value }
      // Only a duration and a count: nothing here says what was on screen.
      Self.log.notice(
        "Froze \(images.count) displays in \(start.duration(to: .now), privacy: .public)")
      return images
    } catch {
      throw ScreenCaptureError(error)
    }
  }

  func image(
    of window: ScreenWindow, includesShadow: Bool
  ) async throws(ScreenCaptureError) -> WindowImage {
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(
        true, onScreenWindowsOnly: true)
      guard let target = content.windows.first(where: { $0.windowID == window.id }) else {
        throw ScreenCaptureError.windowGone
      }
      let filter = SCContentFilter(desktopIndependentWindow: target)
      let configuration = SCStreamConfiguration()
      configuration.ignoreShadowsSingleWindow = !includesShadow
      // Also captures the part of the window that is beyond the edge of the display.
      configuration.ignoreGlobalClipSingleWindow = true
      // macOS shrinks what does not fit, and the shadow is drawn outside the window. The extra room
      // keeps every pixel of the window. CroptCore cuts off what stays empty.
      let margin = includesShadow ? Self.roomForShadow : 0
      let scale = CGFloat(filter.pointPixelScale)
      configuration.width = Int(((target.frame.width + 2 * margin) * scale).rounded())
      configuration.height = Int(((target.frame.height + 2 * margin) * scale).rounded())
      configuration.scalesToFit = false
      configuration.captureResolution = .best
      configuration.showsCursor = false
      // A sheet or a panel in front is another window.
      configuration.includeChildWindows = false
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: configuration)
      return WindowImage(image: image, pixelsPerPoint: scale)
    } catch {
      throw ScreenCaptureError(error)
    }
  }

  /// More points than the largest shadow of macOS reaches on any side of a window.
  private static let roomForShadow: CGFloat = 150

  private static func image(_ filter: SCContentFilter) async throws -> CGImage {
    let configuration = SCStreamConfiguration()
    let scale = CGFloat(filter.pointPixelScale)
    configuration.width = Int((filter.contentRect.width * scale).rounded())
    configuration.height = Int((filter.contentRect.height * scale).rounded())
    configuration.captureResolution = .best
    configuration.showsCursor = false
    return try await SCScreenshotManager.captureImage(
      contentFilter: filter, configuration: configuration)
  }

  func frames(of area: AreaSelection) -> AsyncThrowingStream<CGImage, any Error> {
    let (frames, continuation) = AsyncThrowingStream.makeStream(
      of: CGImage.self, bufferingPolicy: .bufferingNewest(1))
    let streaming = Task {
      do {
        let filter = try await filterWithoutOpenWindows(for: area.display)
        try await AreaStream.run(area, filter: filter, into: continuation)
      } catch {
        continuation.finish(throwing: ScreenCaptureError(error))
      }
    }
    continuation.onTermination = { _ in streaming.cancel() }
    return frames
  }

  /// Leaves out Cropt's windows, which are on screen now.
  ///
  /// macOS can take a moment to list Cropt after its first window opens. Without this wait, the
  /// controls could end up in the image.
  private func filterWithoutOpenWindows(for display: Display) async throws -> SCContentFilter {
    for _ in 0..<20 {
      let (filter, isCroptLeftOut) = try await filterWithoutCropt(for: display)
      if isCroptLeftOut { return filter }
      try await Task.sleep(for: .milliseconds(50))
    }
    throw ScreenCaptureError.failed
  }

  /// Also says whether macOS knows Cropt. It may not list Cropt while it has no windows, and then
  /// there is nothing to leave out.
  private func filterWithoutCropt(
    for display: Display
  ) async throws -> (filter: SCContentFilter, isCroptLeftOut: Bool) {
    let content = try await Self.shareableContent()
    guard let target = content.displays.first(where: { $0.displayID == display.id }) else {
      throw ScreenCaptureError.failed
    }
    return Self.filterWithoutCropt(for: target, in: content)
  }

  private static func shareableContent() async throws -> SCShareableContent {
    try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
  }

  private static func filterWithoutCropt(
    for target: SCDisplay, in content: SCShareableContent
  ) -> (filter: SCContentFilter, isCroptLeftOut: Bool) {
    let cropt = content.applications.filter { $0.processID == getpid() }
    let filter = SCContentFilter(
      display: target, excludingApplications: cropt, exceptingWindows: [])
    filter.includeMenuBar = true
    return (filter, !cropt.isEmpty)
  }
}
