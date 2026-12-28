import CoreGraphics
import Foundation

/// Something the user can do with the image in an Editor.
public enum EditorAction: Equatable, Sendable {
  /// Put the edited image on the clipboard.
  case copy
  /// Write the edited image to a new file in the user's folder.
  case save
  /// Keep the edited image on `Display`, in front of all windows.
  case pin(on: Display)
  /// Close the window. The Thumbnail keeps what the user did.
  case close
}

/// What Cropt needs to show Editors, each in its own window.
@MainActor
public protocol EditorPresenting: AnyObject {
  /// Opens a window for `editor` on `display`, in front of every app and with the keyboard. The
  /// Editor may have had a window before.
  func show(_ editor: Editor, on display: Display)
  /// Brings the window of `editor` in front of every app, on the display where it is.
  func bringToFront(_ editor: Editor)
  /// Brings every window forward, in the order they are in. Those the user minimised stay in the
  /// Dock, where the user can find them.
  func bringAllToFront()
  /// Closes the window of `editor` without asking anything.
  func close(_ editor: Editor)
}

/// The open Editors. Each belongs to one Thumbnail, which `QuickAccess` shows whenever the Editor
/// does not have the keyboard.
@MainActor
final class OpenEditors {
  private struct Item {
    let editor: Editor
    /// Whether the user can see it. An Editor stays a moment longer than its window, until its
    /// image is in the Thumbnail.
    var hasWindow = true
    var hasFocus = true
    /// Made in advance, or for the last copy or save. It may be of an earlier version.
    var made: Export?
  }

  private let windows: any EditorPresenting
  private let messages: any MessagePresenting
  private let settings: AppSettings
  private var items: [Item] = []
  private var nextNumber = 1

  init(windows: any EditorPresenting, messages: any MessagePresenting, settings: AppSettings) {
    self.windows = windows
    self.messages = messages
    self.settings = settings
  }

  // MARK: Windows

  /// Opens the Editor of `thumbnail` on `display`, or brings back the one that is open. Tells the
  /// user when it cannot, and returns whether it worked.
  func open(_ thumbnail: Thumbnail, on display: Display) async -> Bool {
    if let index = index(of: thumbnail.id) {
      let item = items[index]
      items[index].hasWindow = true
      items[index].hasFocus = true
      if item.hasWindow {
        windows.bringToFront(item.editor)
      } else {
        windows.show(item.editor, on: display)
      }
      return true
    }
    guard let image = await thumbnail.original.imageInBackground(),
      let levels = await ImageLevels(of: image)
    else {
      _ = await messages.present(.editorFailed)
      return false
    }
    let editor = Editor(
      id: Editor.ID(number: nextNumber), image: levels, of: thumbnail,
      tool: settings.editorStartingTool,
      styles: settings.editorStartingStyles(
        for: levels.size, pixelsPerPoint: thumbnail.original.info.pixelsPerPoint))
    nextNumber += 1
    items.append(Item(editor: editor, made: thumbnail.export))
    windows.show(editor, on: display)
    return true
  }

  /// Closes the window. The Editor stays until `forget`.
  func closeWindow(of editor: Editor) {
    guard let index = index(of: editor.thumbnail), items[index].hasWindow else { return }
    items[index].hasWindow = false
    items[index].hasFocus = false
    windows.close(editor)
  }

  func forget(_ editor: Editor) {
    items.removeAll { $0.editor.id == editor.id }
  }

  func setFocus(of editor: Editor, to hasFocus: Bool) {
    guard let index = index(of: editor.thumbnail), items[index].hasWindow else { return }
    items[index].hasFocus = hasFocus
  }

  /// One line of the menu for each Editor. An Editor behind other windows is easy to find there,
  /// because Cropt is neither in the Dock nor in the app switcher.
  var menuItems: [AppMenuItem] {
    items.filter(\.hasWindow).map {
      AppMenuItem(
        title: "Show \($0.editor.title)", symbol: "pencil.and.outline",
        command: .showEditor($0.editor.id))
    }
  }

  func bringAllToFront() {
    windows.bringAllToFront()
  }

  // MARK: Finding one

  /// The Editor that has the image of this Thumbnail, also shortly after its window closed.
  func editor(of thumbnail: Thumbnail.ID) -> Editor? {
    index(of: thumbnail).map { items[$0].editor }
  }

  /// The Thumbnail of the Editor in this line of the menu.
  func thumbnail(of id: Editor.ID) -> Thumbnail.ID? {
    items.first { $0.editor.id == id }?.editor.thumbnail
  }

  func hasWindow(_ editor: Editor) -> Bool {
    items.contains { $0.editor.id == editor.id && $0.hasWindow }
  }

  /// Whether the user works in the Editor of this Thumbnail.
  func hasFocus(_ thumbnail: Thumbnail.ID) -> Bool {
    index(of: thumbnail).map { items[$0].hasFocus } ?? false
  }

  private func index(of thumbnail: Thumbnail.ID) -> Int? {
    items.firstIndex { $0.editor.thumbnail == thumbnail }
  }

  // MARK: Images

  /// What the Editor of this Thumbnail shows now, even if the user goes on editing, or `nil` when
  /// no Editor has it.
  func currentImage(of thumbnail: Thumbnail.ID) -> CurrentImage? {
    guard let index = index(of: thumbnail) else { return nil }
    let snapshot = items[index].editor.makeSnapshot()
    if let made = items[index].made, made.id == snapshot.imageID { return .ready(made) }
    return .snapshot(snapshot)
  }

  /// Keeps an Export, so that the next way out does not have to make it again.
  func keep(_ export: Export, of thumbnail: Thumbnail.ID) {
    if let index = index(of: thumbnail) { items[index].made = export }
  }
}
