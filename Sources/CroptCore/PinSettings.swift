extension SettingKey where Value == Double {
  /// How round the corners of Pins are, in points. Zero makes them square.
  public static var pinCornerRadius: Self { Self("pinCornerRadius", default: 8) }
}

extension SettingKey where Value == Bool {
  /// Whether Pins have a shadow.
  public static var pinHasShadow: Self { Self("pinHasShadow", default: true) }
  /// Whether Pins have a thin border.
  public static var pinHasBorder: Self { Self("pinHasBorder", default: false) }
}
