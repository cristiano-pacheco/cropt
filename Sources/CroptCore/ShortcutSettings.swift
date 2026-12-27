extension SettingKey where Value == KeyCombination? {
  /// The global shortcut that starts a Capture, or `nil` when there is none.
  static func shortcut(for start: CaptureStart) -> Self {
    // The key codes of 4, 5 and 6 in Apple's `Events.h`.
    switch start {
    case .area: Self("captureAreaShortcut", default: .optionShift(21))
    case .window: Self("captureWindowShortcut", default: .optionShift(23))
    case .scrolling: Self("captureScrollingShortcut", default: .optionShift(22))
    // Few people need these, and every global shortcut takes keys from other apps.
    case .areaWithSelfTimer: Self("captureAreaWithSelfTimerShortcut", default: nil)
    case .windowWithSelfTimer: Self("captureWindowWithSelfTimerShortcut", default: nil)
    }
  }
}

extension KeyCombination {
  fileprivate static func optionShift(_ keyCode: UInt16) -> Self {
    Self(keyCode: keyCode, modifiers: [.option, .shift])
  }
}

extension SettingKey where Value == [KeyCombination] {
  /// The shortcuts macOS refused the last time, so the user is not told again at every start.
  static var knownRefusedShortcuts: Self { Self("knownRefusedShortcuts", default: []) }
}
