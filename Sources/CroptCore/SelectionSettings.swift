/// What helps the user choose an area. All of it is off until the user turns it on.
///
/// - Area Capture uses all three. With a Self-Timer it never freezes the screen, because the
///   Capture shows the screen at the end of the wait.
/// - Scrolling Capture uses the crosshair and the magnifier while the user chooses the area. It
///   never freezes the screen, because the user then scrolls what is there now.
/// - Window Capture uses none. The user picks a whole window, so there is no pixel to aim at, and a
///   frozen image of a display lacks the parts of the window that something else covers.
extension SettingKey where Value == Bool {
  /// Whether two lines across the display follow the pointer.
  public static var showsCrosshair: Self { Self("showsCrosshair", default: false) }

  /// Whether the pixels around the pointer are shown enlarged.
  public static var showsMagnifier: Self { Self("showsMagnifier", default: false) }

  /// Whether an Area Capture starts with Frozen Screen: the displays as they were at that moment.
  public static var freezesScreen: Self { Self("freezesScreen", default: false) }
}

extension SettingKey where Value == Int {
  /// How many selections said how to select. After a few of them the user knows.
  static var selectionHintsShown: Self { Self("selectionHintsShown", default: 0) }
}
