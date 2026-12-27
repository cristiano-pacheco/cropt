/// What helps the user choose an area. All of it is off until the user turns it on.
extension SettingKey where Value == Bool {
  /// Whether two lines across the display follow the pointer.
  public static var showsCrosshair: Self { Self("showsCrosshair", default: false) }

  /// Whether the pixels around the pointer are shown enlarged.
  public static var showsMagnifier: Self { Self("showsMagnifier", default: false) }

  /// Whether an Area Capture starts with Frozen Screen: the displays as they were at that moment.
  public static var freezesScreen: Self { Self("freezesScreen", default: false) }
}
