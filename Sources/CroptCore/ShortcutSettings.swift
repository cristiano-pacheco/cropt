extension SettingKey where Value == KeyCombination? {
  /// The global shortcut of a Capture Mode, or `nil` when the user removed it.
  static func shortcut(for mode: CaptureMode) -> Self {
    // The key codes of 4, 5 and 6 in Apple's `Events.h`.
    switch mode {
    case .area: Self("captureAreaShortcut", default: .optionShift(21))
    case .window: Self("captureWindowShortcut", default: .optionShift(23))
    case .scrolling: Self("captureScrollingShortcut", default: .optionShift(22))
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
