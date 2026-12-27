import AppKit
import CroptCore

extension NSScreen {
  /// The screen of `display`, or the one with the keyboard when `display` was unplugged.
  static func showing(_ display: Display) -> NSScreen? {
    screens.first { $0.displayID == display.id } ?? main
  }

  /// The number macOS gives the display, or `nil` when macOS does not say.
  var displayID: CGDirectDisplayID? {
    deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
  }
}
