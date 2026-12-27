extension SettingKey where Value == SaveFolder? {
  /// Where captures are saved, or `nil` until the user confirms a folder.
  public static var saveFolder: Self { Self("saveFolder", default: nil) }
}

extension SettingKey where Value == String {
  /// How saved files are named. `{date}` and `{time}` stand for those of the Capture.
  public static var fileNamePattern: Self {
    Self("fileNamePattern", default: "Cropt {date} at {time}")
  }
}

extension SettingKey where Value == ImageFormat {
  /// The kind of file that saving and dragging give.
  public static var imageFormat: Self { Self("imageFormat", default: .png) }
}
