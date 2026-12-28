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
  /// Close the window.
  case close
}

/// What Cropt needs to show Editors, each in its own window.
@MainActor
public protocol EditorPresenting: AnyObject {
  /// Opens a window for `editor` on `display`, in front of every app and with the keyboard.
  func show(_ editor: Editor, on display: Display)
  /// Brings the window of `editor` in front of every app, on the display where it is.
  func bringToFront(_ editor: Editor)
  /// Brings every window forward, in the order they are in. Those the user minimised stay in the
  /// Dock, where the user can find them.
  func bringAllToFront()
  /// Closes the window of `editor` without asking anything.
  func close(_ editor: Editor)
}

/// The open Editors, and how their images leave Cropt.
@MainActor
final class OpenEditors {
  private let windows: any EditorPresenting
  private let copier: ExportCopier
  private let saver: ExportSaver
  private let running: RunningWork
  private let messages: any MessagePresenting
  private let settings: AppSettings
  private let kept: KeptImages

  private var editors: [Editor] = []
  private var nextNumber = 1
  /// What each Editor saved last, or is saving now.
  private var lastSave: [Editor.ID: EditorContent] = [:]
  /// The Editors that wait for a copy, a save or for the user's answer before they close.
  private var closing: Set<Editor.ID> = []
  /// Made while the pointer comes near the drag handle, so that the drag starts at once.
  private var prepared: [Editor.ID: EditorExport] = [:]
  private var preparing: Set<Editor.ID> = []
  /// What the user is dragging out of each Editor. It counts as exported once it is dropped.
  private var dragged: [Editor.ID: EditorExport] = [:]

  init(
    windows: any EditorPresenting, copier: ExportCopier, saver: ExportSaver,
    running: RunningWork, messages: any MessagePresenting, settings: AppSettings,
    kept: KeptImages
  ) {
    self.windows = windows
    self.copier = copier
    self.saver = saver
    self.running = running
    self.messages = messages
    self.settings = settings
    self.kept = kept
  }

  /// Opens an Editor for `capture` on `display`, and tells the user when it cannot. Returns whether
  /// it worked.
  ///
  /// `thumbnail` is where the Capture came from, or `nil` when it has no Thumbnail.
  func open(
    _ capture: Export, from thumbnail: Thumbnail.ID?, on display: Display
  ) async -> Bool {
    guard let image = await capture.imageInBackground(), let levels = await ImageLevels(of: image)
    else {
      _ = await messages.present(.editorFailed)
      return false
    }
    let editor = Editor(
      id: Editor.ID(number: nextNumber), image: levels, capture: capture, thumbnail: thumbnail,
      tool: settings.editorStartingTool,
      styles: settings.editorStartingStyles(
        for: levels.size, pixelsPerPoint: capture.info.pixelsPerPoint))
    nextNumber += 1
    editors.append(editor)
    windows.show(editor, on: display)
    return true
  }

  /// Copies what `editor` shows now, even if the user goes on editing.
  func copy(from editor: Editor) async {
    let snapshot = editor.makeSnapshot()
    await run(.copy, in: editor) { [copier] in
      let export = await snapshot.exportInBackground()
      guard await copier.copy(export?.export, from: .editor(editor.id)), let export else {
        return false
      }
      editor.didExport(export)
      return true
    }
  }

  /// Gives what `editor` shows now, to pin it. `nil` when it cannot be drawn.
  func exportForPin(from editor: Editor) async -> (export: Export, sizeOnScreen: CGSize)? {
    let snapshot = editor.makeSnapshot()
    guard let export = await snapshot.exportInBackground() else { return nil }
    let size = snapshot.content.crop.size
    let scale = editor.info.pixelsPerPoint
    return (export.export, CGSize(width: size.width / scale, height: size.height / scale))
  }

  /// Saves what `editor` shows now, even if the user goes on editing.
  func save(from editor: Editor) async {
    // Once for each version, or an impatient second click would write a second file.
    let isSaving = running.newest(.saveFromEditor, from: .editor(editor.id)) != nil
    if isSaving, lastSave[editor.id]?.looksSame(as: editor.content) == true { return }
    let snapshot = editor.makeSnapshot()
    lastSave[editor.id] = snapshot.content
    await run(.saveFromEditor, in: editor) { [saver, messages] in
      guard let export = await snapshot.exportInBackground() else {
        _ = await messages.present(.saveFailed)
        return false
      }
      guard await saver.save(export.export) else { return false }
      editor.didExport(export, asFile: true)
      return true
    }
  }

  private func run(
    _ kind: RunningWork.Kind, in editor: Editor, _ work: @escaping @MainActor () async -> Bool
  ) async {
    _ = await running.run(kind, from: .editor(editor.id)) {
      let hasWorked = await work()
      if !hasWorked { editor.exportFailed() }
      return hasWorked
    }
  }

  /// Makes what `exportForDragging` needs, away from the main thread, with the file for `options`.
  func prepareForDragging(from editor: Editor, with options: ExportOptions) async {
    let current = currentExport(of: editor)
    guard isOpen(editor), current?.export.isPrepared(for: options) != true,
      preparing.insert(editor.id).inserted
    else { return }
    defer { preparing.remove(editor.id) }
    let made =
      if let current { current } else { await editor.makeSnapshot().exportInBackground() }
    guard var export = made, let ready = await export.export.prepared(for: options) else { return }
    export.export = ready
    if isOpen(editor) { prepared[editor.id] = export }
  }

  /// Gives what the user starts to drag out. macOS cannot wait for it, so what was not prepared is
  /// made here and now.
  func exportForDragging(from editor: Editor) -> Export? {
    var export = currentExport(of: editor) ?? editor.makeSnapshot().export()
    // It may have been made long ago, but it is the newest that leaves Cropt.
    export?.number = editor.takeExportNumber()
    dragged[editor.id] = export
    return export?.export
  }

  func fileWasDropped(from editor: Editor) {
    if let export = dragged.removeValue(forKey: editor.id) { editor.didExport(export) }
  }

  /// Closes `editor`, unless the user wants to keep what never left Cropt. Returns whether it
  /// closed.
  func close(_ editor: Editor) async -> Bool {
    guard isOpen(editor), closing.insert(editor.id).inserted else { return false }
    defer { closing.remove(editor.id) }
    await running.finish(from: .editor(editor.id))
    guard await mayClose(editor) else { return false }

    windows.close(editor)
    editors.removeAll { $0.id == editor.id }
    dragged[editor.id] = nil
    prepared[editor.id] = nil
    lastSave[editor.id] = nil
    return true
  }

  /// Asks about every Editor with changes that never left Cropt. Returns `false` when the user
  /// wants to stay.
  func mayQuit() async -> Bool {
    for editor in editors where editor.hasUnexportedChanges {
      windows.bringToFront(editor)  // So the user sees which image the question is about.
      guard await mayClose(editor) else { return false }
    }
    return true
  }

  var hasUnexportedChanges: Bool { editors.contains(where: \.hasUnexportedChanges) }

  /// The Captures in an Editor that quitting would lose, without those `mayQuit` asks about.
  var unkeptCaptures: Set<CaptureInfo.ID> {
    Set(editors.filter { !isKept($0) && !$0.hasUnexportedChanges }.map(\.info.id))
  }

  /// Whether what `editor` shows is still somewhere after Cropt quits.
  private func isKept(_ editor: Editor) -> Bool {
    editor.imageID.map(kept.contains) ?? false
  }

  /// Whether the Capture of this Thumbnail is in an Editor.
  func isEditing(_ thumbnail: Thumbnail.ID) -> Bool {
    editors.contains { $0.thumbnail == thumbnail }
  }

  /// One line of the menu for each Editor. An Editor behind other windows has no other way back,
  /// because Cropt is neither in the Dock nor in the app switcher.
  var menuItems: [AppMenuItem] {
    editors.map {
      AppMenuItem(title: "Show \($0.title)", shortcut: nil, command: .showEditor($0.id))
    }
  }

  func bringToFront(_ id: Editor.ID) {
    if let editor = editors.first(where: { $0.id == id }) { windows.bringToFront(editor) }
  }

  func bringAllToFront() {
    windows.bringAllToFront()
  }

  func isOpen(_ editor: Editor) -> Bool { isOpen(editor.id) }

  func isOpen(_ id: Editor.ID) -> Bool {
    editors.contains { $0.id == id }
  }

  /// Asks the user when closing `editor` would lose something.
  private func mayClose(_ editor: Editor) async -> Bool {
    if editor.hasUnexportedChanges { return await messages.present(.unexportedChanges) }
    if editor.isLastChanceToExport, !isKept(editor) {
      return await messages.present(.onlyCopyInEditor)
    }
    return true
  }

  /// The Export of exactly what `editor` shows now, when there is one already.
  private func currentExport(of editor: Editor) -> EditorExport? {
    [prepared[editor.id], editor.lastExport].compactMap(\.self)
      .first { $0.content.looksSame(as: editor.content) }
  }
}
