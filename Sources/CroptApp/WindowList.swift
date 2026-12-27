import AppKit
import CroptCore

/// Asks macOS which windows are on screen, from front to back.
///
/// ScreenCaptureKit also lists windows, but it does not promise an order.
@MainActor
enum WindowList {
  /// Finds windows as they are now.
  static func makePicker() -> WindowPicker {
    WindowPicker(windows: windows(), displays: NSScreen.screens.compactMap(PlacedDisplay.init))
  }

  private static func windows() -> [ScreenWindow] {
    let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
    let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]]
    return (list ?? []).compactMap(ScreenWindow.init)
  }
}

extension ScreenWindow {
  /// Reads the facts Cropt needs. macOS may also give the title, which is private: never read it.
  fileprivate init?(_ facts: [CFString: Any]) {
    guard
      let id = facts[kCGWindowNumber] as? UInt32,
      let bounds = facts[kCGWindowBounds] as? NSDictionary,
      let frame = CGRect(dictionaryRepresentation: bounds),
      let layer = facts[kCGWindowLayer] as? Int,
      let opacity = facts[kCGWindowAlpha] as? Double,
      let owner = facts[kCGWindowOwnerPID] as? pid_t
    else { return nil }
    self.init(id: id, frame: frame, layer: layer, opacity: opacity, isCropt: owner == getpid())
  }
}

extension PlacedDisplay {
  /// Says where a macOS screen is, or returns `nil` when macOS does not say which display it is.
  init?(_ screen: NSScreen) {
    guard let display = Display(screen) else { return nil }
    // `NSScreen` measures from the bottom left corner. Windows and CroptCore use the top left.
    self.init(display: display, origin: CGDisplayBounds(display.id).origin)
  }
}
