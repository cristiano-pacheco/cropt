import AppKit
import CroptCore
import ScreenCaptureKit

/// Captures the real displays with ScreenCaptureKit.
@MainActor
final class DisplayScreen: ScreenCapturing {
  private static let permissionSettings = URL(
    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")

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
      let configuration = SCStreamConfiguration()
      let scale = CGFloat(filter.pointPixelScale)
      configuration.width = Int((filter.contentRect.width * scale).rounded())
      configuration.height = Int((filter.contentRect.height * scale).rounded())
      configuration.captureResolution = .best
      configuration.showsCursor = false
      return try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: configuration)
    } catch {
      throw ScreenCaptureError(error)
    }
  }

  func frames(of area: AreaSelection) -> AsyncThrowingStream<CGImage, any Error> {
    let (frames, continuation) = AsyncThrowingStream.makeStream(
      of: CGImage.self, bufferingPolicy: .bufferingNewest(1))
    let recording = Task {
      do {
        let filter = try await filterWithoutOpenWindows(for: area.display)
        try await AreaStream.run(area, filter: filter, into: continuation)
      } catch {
        continuation.finish(throwing: ScreenCaptureError(error))
      }
    }
    continuation.onTermination = { _ in recording.cancel() }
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
    let content = try await SCShareableContent.excludingDesktopWindows(
      false, onScreenWindowsOnly: false)
    guard let target = content.displays.first(where: { $0.displayID == display.id }) else {
      throw ScreenCaptureError.failed
    }
    let cropt = content.applications.filter { $0.processID == getpid() }
    let filter = SCContentFilter(
      display: target, excludingApplications: cropt, exceptingWindows: [])
    filter.includeMenuBar = true
    return (filter, !cropt.isEmpty)
  }
}
