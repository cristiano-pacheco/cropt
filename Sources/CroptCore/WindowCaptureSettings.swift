extension SettingKey where Value == Bool {
  /// Whether a Window Capture includes the shadow of the window.
  public static var includesShadow: Self { Self("includesShadow", default: true) }
}
