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
      let content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: false)
      guard let target = content.displays.first(where: { $0.displayID == display.id }) else {
        throw ScreenCaptureError.failed
      }
      // macOS may not list Cropt while it has no windows. Then there is nothing to leave out.
      let cropt = content.applications.filter { $0.processID == getpid() }
      let filter = SCContentFilter(
        display: target, excludingApplications: cropt, exceptingWindows: [])
      filter.includeMenuBar = true

      let configuration = SCStreamConfiguration()
      let scale = CGFloat(filter.pointPixelScale)
      configuration.width = Int((filter.contentRect.width * scale).rounded())
      configuration.height = Int((filter.contentRect.height * scale).rounded())
      configuration.captureResolution = .best
      configuration.showsCursor = false
      return try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: configuration)
    } catch let error as ScreenCaptureError {
      throw error
    } catch SCStreamError.userDeclined {
      throw .permissionDenied
    } catch {
      throw .failed
    }
  }
}
