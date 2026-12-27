import AppKit

extension NSApplication {
  /// Makes Cropt the app in use, so its windows are in front and get the keyboard.
  ///
  /// The user often starts from a Thumbnail or a shortcut, and then another app is still in use.
  /// `activate()` only asks, and macOS 26 says no in that case: the window opens behind the others.
  func takeFocus() {
    activate(ignoringOtherApps: true)
  }

  /// Shows `window` in front of every app, with the keyboard.
  func bringToFront(_ window: NSWindow) {
    takeFocus()
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    // If macOS ever refuses the focus, the user still sees the window.
    window.orderFrontRegardless()
  }
}
