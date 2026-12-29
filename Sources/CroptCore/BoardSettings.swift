extension SettingKey where Value == BoardLayout {
  /// How images lie on the Board. The Board changes it, not the settings window.
  static var boardLayout: Self { Self("boardLayout", default: .grid) }
  /// The last tidy layout, in which new images arrive while `boardLayout` is Free.
  static var boardTidyLayout: Self { Self("boardTidyLayout", default: .grid) }
}
