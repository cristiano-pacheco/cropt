import AppKit

/// Keeps the buttons that close, minimise and enlarge a window in the middle of a bar that is higher
/// than a title bar.
@MainActor
final class WindowButtons {
  /// From the left edge of the window to the first button.
  private static let start: CGFloat = 18
  private static let step: CGFloat = 23

  private weak var window: NSWindow?
  private let buttons: [NSButton]
  private var isPlacing = false

  init(of window: NSWindow) {
    self.window = window
    buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
      .compactMap(window.standardWindowButton)
    // macOS puts them back whenever it lays out the title bar.
    for button in buttons {
      button.postsFrameChangedNotifications = true
      NotificationCenter.default.addObserver(
        self, selector: #selector(place), name: NSView.frameDidChangeNotification, object: button)
    }
    // It does not always tell, such as at the end of a resize.
    for name in [NSWindow.didResizeNotification, NSWindow.didUpdateNotification] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(place), name: name, object: window)
    }
    place()
  }

  @objc func place() {
    guard !isPlacing, let window, !window.styleMask.contains(.fullScreen) else { return }
    isPlacing = true
    defer { isPlacing = false }
    // Moving one can make macOS put another one back.
    for _ in 1...3 where !buttons.enumerated().allSatisfy({ isInPlace($1, $0) }) {
      for (index, button) in buttons.enumerated() {
        if let origin = origin(of: button, index) { button.setFrameOrigin(origin) }
      }
    }
  }

  private func isInPlace(_ button: NSButton, _ index: Int) -> Bool {
    origin(of: button, index).map { $0 == button.frame.origin } ?? true
  }

  private func origin(of button: NSButton, _ index: Int) -> CGPoint? {
    guard let bar = unsafe button.superview else { return nil }
    let top = (Metrics.barHeight - button.frame.height) / 2
    return CGPoint(
      x: Self.start + CGFloat(index) * Self.step,
      y: bar.isFlipped ? top : bar.bounds.height - top - button.frame.height)
  }
}
