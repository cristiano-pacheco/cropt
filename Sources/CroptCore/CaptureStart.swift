/// A way to start a Capture: a Capture Mode, with or without a Self-Timer. Each one is a line of
/// the menu and can have a global shortcut.
public enum CaptureStart: CaseIterable, Sendable {
  /// A rectangle the user drags.
  case area
  /// One window the user clicks.
  case window
  /// A rectangle the user drags and then scrolls.
  case scrolling
  /// Like `area`, with a Self-Timer between choosing and capturing.
  case areaWithSelfTimer
  /// Like `window`, with a Self-Timer between choosing and capturing.
  case windowWithSelfTimer

  /// What the menu and the settings call it.
  public var title: String {
    switch self {
    case .area: "Capture Area"
    case .window: "Capture Window"
    case .scrolling: "Capture Scrolling Content"
    case .areaWithSelfTimer: "Capture Area with Self-Timer"
    case .windowWithSelfTimer: "Capture Window with Self-Timer"
    }
  }

  /// The SF Symbol beside the title in the menu.
  var symbol: String {
    switch self {
    case .area: "rectangle.dashed"
    case .window: "macwindow"
    case .scrolling: "arrow.up.and.down.text.horizontal"
    case .areaWithSelfTimer, .windowWithSelfTimer: "timer"
    }
  }

  /// Whether a Self-Timer runs before the Capture.
  public var usesSelfTimer: Bool {
    self == .areaWithSelfTimer || self == .windowWithSelfTimer
  }

  /// What starts it.
  var command: AppCommand {
    switch self {
    case .area: .captureArea
    case .window: .captureWindow
    case .scrolling: .captureScrolling
    case .areaWithSelfTimer: .captureAreaWithSelfTimer
    case .windowWithSelfTimer: .captureWindowWithSelfTimer
    }
  }
}
