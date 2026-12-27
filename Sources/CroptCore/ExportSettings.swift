extension SettingKey where Value == Bool {
  /// Whether exported images have one pixel for each point of the display they came from.
  public static var scalesTo1x: Self { Self("scalesTo1x", default: false) }
  /// Whether exported images use the sRGB colours that every tool understands.
  public static var convertsToSRGB: Self { Self("convertsToSRGB", default: false) }
  /// Whether exported images get a thin border.
  public static var addsBorder: Self { Self("addsBorder", default: false) }
}
