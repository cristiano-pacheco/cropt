/// Something Cropt tells the user in a small window.
public struct AppMessage: Equatable, Sendable {
  /// What happened, in one short sentence.
  public let title: String
  /// What the user can do about it.
  public let text: String
  /// The title of the button that helps, or `nil` when the message can only be closed.
  public let actionTitle: String?
  /// The title of the button that only closes the message, when there is also an action.
  public private(set) var dismissTitle = "Not Now"
  /// Whether the action loses something, so it must not be chosen by pressing Return in a hurry.
  public private(set) var isDestructive = false

  static let permissionNeeded = AppMessage(
    title: "Cropt needs your permission to capture the screen",
    text: """
      macOS calls this permission Screen Recording. Cropt only takes still images, and they \
      never leave your Mac.

      Turn on Cropt in System Settings > Privacy & Security > Screen & System Audio Recording. \
      Then quit Cropt and open it again.
      """,
    actionTitle: "Open System Settings")

  static let captureFailed = AppMessage(
    title: "Cropt could not capture the screen",
    text: "Nothing was captured. Try again.",
    actionTitle: nil)

  static let captureWouldBeLost = AppMessage(
    title: "This capture would be lost",
    text: """
      Nothing is set to happen after a capture. Choose at least one action, such as showing the \
      thumbnail, in Settings > General. Then capture again.
      """,
    actionTitle: "Open Settings")

  static let windowGone = AppMessage(
    title: "That window is no longer on screen",
    text: "It was closed, hidden or minimised before Cropt captured it. Choose a window again.",
    actionTitle: nil)

  static let copyFailed = AppMessage(
    title: "Cropt could not copy the capture",
    text: "The image is not on the clipboard. Try again.",
    actionTitle: nil)

  static func saveFolderUnavailable(_ folder: SaveFolder) -> AppMessage {
    AppMessage(
      title: "Cropt can no longer save in “\(folder.name)”",
      text: """
        The folder was deleted, or macOS no longer lets Cropt use it. The capture is not saved \
        yet. Choose a folder to save it.
        """,
      actionTitle: "Choose Folder")
  }

  static let saveFolderRefused = AppMessage(
    title: "Cropt cannot save in that folder",
    text: "macOS did not let Cropt remember it. Choose another folder.",
    actionTitle: "Choose Folder")

  static let saveFailed = AppMessage(
    title: "Cropt could not save the capture",
    text: """
      The capture is still open in Cropt. The disk may be full or may not accept the file name. \
      Free some space, or choose another folder or name in Settings, and save again.
      """,
    actionTitle: nil)

  static let pinFailed = AppMessage(
    title: "Cropt could not pin the capture",
    text: "Your Mac may be low on memory. Close some windows and try again.",
    actionTitle: nil)

  static let editorFailed = AppMessage(
    title: "Cropt could not open the Editor",
    text: "Your Mac may be low on memory. Close some windows and try again.",
    actionTitle: nil)

  static let unexportedChanges = AppMessage(
    title: "Close without exporting your changes?",
    text: "You have not copied, saved or dragged out this version of the image. It will be lost.",
    actionTitle: "Discard Changes", dismissTitle: "Keep Editing", isDestructive: true)

  static let onlyCopyInEditor = AppMessage(
    title: "Close and lose this capture?",
    text: """
      The last copy or save did not work. After this window closes, you cannot copy or save this \
      capture any more.
      """,
    actionTitle: "Discard Capture", dismissTitle: "Keep Open", isDestructive: true)

  /// Quitting would lose `count` Captures.
  static func quittingLosesCaptures(_ count: Int) -> AppMessage {
    let isOne = count == 1
    let them = isOne ? "it" : "them"
    return AppMessage(
      title: isOne ? "Quit and lose 1 capture?" : "Quit and lose \(count) captures?",
      text: """
        You have not saved \(them), copied \(them) as an image or dragged \(them) into another \
        app. Quitting also closes pins, ends a scrolling capture and deletes copied files. Cropt \
        keeps no history, so you cannot get \(them) back.
        """,
      actionTitle: "Quit and Discard", dismissTitle: "Cancel", isDestructive: true)
  }

  static let dragFailed = AppMessage(
    title: "Cropt could not prepare the image for dragging",
    text: "Your disk may be full. Copy the image instead, or free some space and try again.",
    actionTitle: nil)

  /// `shortcuts` are lines such as `Capture Area (⌥⇧4)`.
  static func shortcutsNotWorking(
    _ shortcuts: [String], menuBarIconIsShown: Bool
  ) -> AppMessage {
    let otherWay = " The Cropt icon in the menu bar still does everything."
    return AppMessage(
      title: "Some keyboard shortcuts do not work",
      text: """
        Cropt could not turn these on. Another app may be using the same keys.

        \(shortcuts.joined(separator: "\n"))

        Choose other keys or remove them in Settings > Shortcuts.\
        \(menuBarIconIsShown ? otherWay : "")
        """,
      actionTitle: "Open Settings")
  }

  static let hidingMenuBarIcon = AppMessage(
    title: "Hide the Cropt icon?",
    text: """
      Cropt keeps running, and your keyboard shortcuts keep working. To see these settings or to \
      quit, open Cropt again, for example from the Applications folder or with Spotlight.

      The Self-Timer starts from the menu of the icon. To use it without the icon, add a shortcut \
      for it in Settings > Shortcuts.
      """,
    actionTitle: "Hide Icon", dismissTitle: "Keep Icon")

  static let startAtLoginFailed = AppMessage(
    title: "Cropt could not change whether it starts at login",
    text: """
      macOS did not accept the change. Make sure that Cropt is in your Applications folder and try \
      again, or change it in System Settings > General > Login Items & Extensions.
      """,
    actionTitle: "Open System Settings")

  static let temporaryFileNotDeleted = AppMessage(
    title: "Cropt could not delete a temporary image",
    text: """
      A copy of a capture is still in Cropt's private folder on this Mac. Cropt tries to delete \
      it again the next time it opens.
      """,
    actionTitle: nil)
}

/// Shows messages to the user.
@MainActor
public protocol MessagePresenting: AnyObject {
  /// Shows `message` until the user closes it. Returns whether the user chose its action.
  func present(_ message: AppMessage) async -> Bool
}
