/// The way the user chooses what to capture.
public enum CaptureMode: CaseIterable, Sendable {
  /// A rectangle the user drags.
  case area
  /// One window the user clicks.
  case window
  /// A rectangle the user drags and then scrolls.
  case scrolling

  /// What the menu and the settings call it.
  public var title: String {
    switch self {
    case .area: "Capture Area"
    case .window: "Capture Window"
    case .scrolling: "Capture Scrolling Content"
    }
  }

  /// What starts it.
  var command: AppCommand {
    switch self {
    case .area: .captureArea
    case .window: .captureWindow
    case .scrolling: .captureScrolling
    }
  }
}
