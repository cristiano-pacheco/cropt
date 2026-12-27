import AppKit

extension NSScreen {
  /// The number macOS gives the display, or `nil` when macOS does not say.
  var displayID: CGDirectDisplayID? {
    deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
  }
}
