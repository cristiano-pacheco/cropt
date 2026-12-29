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

  static func copyFailed(_ source: ExportSource) -> AppMessage {
    AppMessage(
      title: "Cropt could not copy the \(source.name)",
      text: "The image is not on the clipboard. Try again.",
      actionTitle: nil)
  }

  static func saveFolderUnavailable(
    _ folder: SaveFolder, for source: ExportSource
  ) -> AppMessage {
    AppMessage(
      title: "Cropt can no longer save in “\(folder.name)”",
      text: """
        The folder was deleted, or macOS no longer lets Cropt use it. The \(source.name) is not \
        saved yet. Choose a folder to save it.
        """,
      actionTitle: "Choose Folder")
  }

  static let saveFolderRefused = AppMessage(
    title: "Cropt cannot save in that folder",
    text: "macOS did not let Cropt remember it. Choose another folder.",
    actionTitle: "Choose Folder")

  static func saveFailed(_ source: ExportSource) -> AppMessage {
    AppMessage(
      title: "Cropt could not save the \(source.name)",
      text: """
        The \(source.name) is still open in Cropt. The disk may be full or may not accept the file \
        name. Free some space, or choose another folder or name in Settings, and save again.
        """,
      actionTitle: nil)
  }

  static let nothingToPaste = AppMessage(
    title: "There is no image to paste",
    text: "Copy an image or an image file first. Then paste again.",
    actionTitle: nil)

  /// The files called `names`, and `nameless` images without a file, are not on the Board. `others`
  /// that came with them are.
  static func unreadableImages(
    _ names: [String], nameless: Int = 0, others: Int
  ) -> AppMessage {
    let most = 5
    var list = names.prefix(most).map { "“\($0)”" }
    if names.count > most { list.append("and \(names.count - most) more") }
    if nameless > 0 { list.append("\(nameless) without a name") }
    let count = names.count + nameless
    let isOne = count == 1
    let rest = others == 0 ? "" : " The other images are on the Board."
    return AppMessage(
      title: "Cropt could not add "
        + (isOne
          ? names.isEmpty ? "the image" : list[0]
          : "\(count) \(nameless == 0 ? "files" : "images")"),
      text: """
        \(isOne ? "" : list.joined(separator: "\n") + "\n\n")\
        macOS cannot read \(isOne ? "it as an image" : "them as images"). Open \
        \(isOne ? "it" : "each") in another app, export it as PNG or JPEG and add that.\(rest)
        """,
      actionTitle: nil)
  }

  /// `count` Captures are not on the Board, and `others` that came with them are.
  static func capturesNotAdded(_ count: Int, others: Int) -> AppMessage {
    AppMessage(
      title: count == 1
        ? "Cropt could not add the capture to the Board"
        : "Cropt could not add \(count) captures to the Board",
      text: """
        Your Mac may be low on memory. Close some windows and try again.\
        \(others == 0 ? "" : " The other captures are on the Board.")
        """,
      actionTitle: nil)
  }

  static let boardTooLarge = AppMessage(
    title: "The Board is too large for one image",
    text: """
      Nothing was copied, saved or dragged out. Cropt never makes the image smaller or cuts it by itself. Use \
      fewer or smaller images, and try again.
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

  /// Quitting would lose this many `captures`, and what is on the Board with `board`. At least one
  /// of the two is there.
  static func quittingLoses(captures: Int, board: Bool) -> AppMessage {
    var lost: [String] = []
    if captures > 0 { lost.append(captures == 1 ? "1 capture" : "\(captures) captures") }
    if board { lost.append("the Board") }
    let them = captures + (board ? 1 : 0) == 1 ? "it" : "them"
    // What quitting does to Captures says nothing about the Board.
    let alsoEnds =
      captures > 0
      ? " Quitting also closes pins, ends a scrolling capture and deletes copied files."
      : " Quitting also deletes copied files."
    return AppMessage(
      title: "Quit and lose \(lost.joined(separator: " and "))?",
      text: """
        You have not saved \(them), copied \(them) as an image or dragged \(them) into another \
        app, or you edited \(them) afterwards.\(alsoEnds) Cropt keeps nothing after it quits, so \
        you cannot get \(them) back.
        """,
      actionTitle: "Quit and Discard", dismissTitle: "Cancel", isDestructive: true)
  }

  /// Closing all `count` Thumbnails would lose those that Recently Closed has no room for.
  static func closingLosesCaptures(_ count: Int, kept: Int) -> AppMessage {
    AppMessage(
      title: "Close all \(count) captures?",
      text:
        "Cropt can bring back only the last \(kept). The others are lost if you did not save them.",
      actionTitle: "Close All", dismissTitle: "Cancel", isDestructive: true)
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
