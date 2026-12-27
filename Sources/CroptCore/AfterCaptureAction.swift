/// Something the user has chosen to happen automatically after every Capture.
public enum AfterCaptureAction: String, CaseIterable, Codable, Sendable {
  /// Show the Capture in Quick Access.
  case showThumbnail
  /// Put the Capture on the clipboard. Off by default: it replaces what the user copied before.
  case copy
  /// Write the Capture to a new file in the user's folder.
  case save
  /// Open the Capture in the Editor.
  case openEditor
  /// Keep the Capture floating above other windows.
  case pin

  /// The text the user reads.
  public var title: String {
    switch self {
    case .showThumbnail: "Show the thumbnail"
    case .copy: "Copy"
    case .save: "Save"
    case .openEditor: "Open the Editor"
    case .pin: "Pin to the screen"
    }
  }
}

extension SettingKey where Value == Set<AfterCaptureAction> {
  /// What happens after every Capture. Without any, a Capture would be lost.
  public static var afterCaptureActions: Self {
    Self("afterCaptureActions", default: [.showThumbnail])
  }
}

extension AppMessage {
  static let captureWouldBeLost = AppMessage(
    title: "This capture would be lost",
    text: """
      Nothing is set to happen after a capture. Choose at least one action, such as showing the \
      thumbnail, in Settings > General. Then capture again.
      """,
    actionTitle: "Open Settings")
}
