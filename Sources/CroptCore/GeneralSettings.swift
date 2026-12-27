extension SettingKey where Value == Bool {
  /// Whether Cropt makes a sound when it takes a Capture. On at first, as in macOS: after a
  /// Self-Timer or on another display, the sound says when it happened.
  public static var playsSounds: Self { Self("playsSounds", default: true) }
  /// Change it only with `AppController.changeMenuBarIcon`, which explains how to get back.
  static var showsMenuBarIcon: Self { Self("showsMenuBarIcon", default: true) }
  /// Whether the user already read what hiding the menu bar icon means, and hid it.
  static var knowsHiddenIcon: Self { Self("knowsHiddenIcon", default: false) }
}

/// What Cropt needs to make sounds.
@MainActor
public protocol SoundPlaying: AnyObject {
  /// Plays the sound of a new Capture, and returns at once.
  func playCaptureSound()
}

/// What Cropt needs from the menu bar.
@MainActor
public protocol MenuBarPresenting: AnyObject {
  /// Whether the Cropt icon is in the menu bar. It is not, until Cropt shows it.
  var showsIcon: Bool { get set }
}
