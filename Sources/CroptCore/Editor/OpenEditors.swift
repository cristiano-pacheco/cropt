import CoreGraphics
import Foundation

/// Something the user can do with the image in an Editor.
public enum EditorAction: Equatable, Sendable {
  /// Put the edited image on the clipboard.
  case copy
  /// Write the edited image to a new file in the user's folder.
  case save
  /// Close the window.
  case close
}

/// What Cropt needs to show Editors, each in its own window.
@MainActor
public protocol EditorPresenting: AnyObject {
  /// Opens a window for `editor`, or brings its window to the front.
  func show(_ editor: Editor)
  /// Closes the window of `editor` without asking anything.
  func close(_ editor: Editor)
}

/// The open Editors, and how their images leave Cropt.
@MainActor
final class OpenEditors {
  private let windows: any EditorPresenting
  private let copier: ExportCopier
  private let saver: ExportSaver
  private let messages: any MessagePresenting

  private var editors: [Editor] = []
  private var nextNumber = 1
  private var runningSaves: [Editor.ID: Task<Bool, Never>] = [:]
  /// The Editors that wait for a save or for the user's answer before they close.
  private var closing: Set<Editor.ID> = []
  /// Made while the pointer comes near the drag handle, so that the drag starts at once.
  private var prepared: [Editor.ID: EditorExport] = [:]
  /// What the user is dragging out of each Editor. It counts as exported once it is dropped.
  private var dragged: [Editor.ID: EditorExport] = [:]

  init(
    windows: any EditorPresenting, copier: ExportCopier, saver: ExportSaver,
    messages: any MessagePresenting
  ) {
    self.windows = windows
    self.copier = copier
    self.saver = saver
    self.messages = messages
  }

  /// Opens an Editor for `capture`, and tells the user when it cannot. Returns whether it worked.
  ///
  /// `thumbnail` is where the Capture came from, or `nil` when it has no Thumbnail.
  func open(_ capture: Export, from thumbnail: Thumbnail.ID?) async -> Bool {
    guard let image = await capture.imageInBackground(), let levels = await ImageLevels(of: image)
    else {
      _ = await messages.present(.editorFailed)
      return false
    }
    let editor = Editor(
      id: Editor.ID(number: nextNumber), image: levels, takenAt: capture.takenAt,
      thumbnail: thumbnail)
    nextNumber += 1
    editors.append(editor)
    windows.show(editor)
    return true
  }

  func copy(from editor: Editor) async {
    let export = await makeExport(of: editor)
    if await copier.copy(export?.export), let export { editor.didExport(export) }
  }

  func save(from editor: Editor) async {
    // Once at a time, or an impatient second click would write a second file.
    guard runningSaves[editor.id] == nil else { return }
    let save = Task {
      guard let export = await makeExport(of: editor) else {
        _ = await messages.present(.saveFailed)
        return false
      }
      guard await saver.save(export.export) else { return false }
      editor.didExport(export, asFile: true)
      return true
    }
    runningSaves[editor.id] = save
    _ = await save.value
    runningSaves[editor.id] = nil
  }

  /// Makes what `exportForDragging` needs, away from the main thread.
  func prepareForDragging(from editor: Editor) async {
    guard isOpen(editor), currentExport(of: editor) == nil else { return }
    let export = await makeExport(of: editor)
    if isOpen(editor) { prepared[editor.id] = export }
  }

  /// Gives what the user starts to drag out. macOS cannot wait for it, so what was not prepared is
  /// made here and now.
  func exportForDragging(from editor: Editor) -> Export? {
    let export =
      currentExport(of: editor)
      ?? EditorExport(of: editor.content, with: editor.renderer, takenAt: editor.takenAt)
    dragged[editor.id] = export
    return export?.export
  }

  func fileWasDropped(from editor: Editor) {
    if let export = dragged.removeValue(forKey: editor.id) { editor.didExport(export) }
  }

  /// Closes `editor`, unless the user wants to keep changes that never left Cropt. Returns whether
  /// it closed.
  func close(_ editor: Editor) async -> Bool {
    guard isOpen(editor), closing.insert(editor.id).inserted else { return false }
    defer { closing.remove(editor.id) }
    if let save = runningSaves[editor.id] { _ = await save.value }
    guard await mayLoseChanges(of: editor) else { return false }

    windows.close(editor)
    editors.removeAll { $0.id == editor.id }
    dragged[editor.id] = nil
    prepared[editor.id] = nil
    return true
  }

  /// Gets every Editor ready for Cropt to quit. Returns `false` when the user wants to stay.
  func mayQuit() async -> Bool {
    for save in runningSaves.values {
      // The user was told why it failed, and the image is only in the Editor.
      guard await save.value else { return false }
    }
    for editor in editors where editor.hasUnexportedChanges {
      windows.show(editor)  // So the user sees which image the question is about.
      guard await mayLoseChanges(of: editor) else { return false }
    }
    return true
  }

  func isOpen(_ editor: Editor) -> Bool {
    editors.contains { $0.id == editor.id }
  }

  private func mayLoseChanges(of editor: Editor) async -> Bool {
    guard editor.hasUnexportedChanges else { return true }
    return await messages.present(.unexportedChanges)
  }

  /// The Export of exactly what `editor` shows now, when there is one already.
  private func currentExport(of editor: Editor) -> EditorExport? {
    [prepared[editor.id], editor.lastExport].compactMap(\.self)
      .first { $0.content.looksSame(as: editor.content) }
  }

  private func makeExport(of editor: Editor) async -> EditorExport? {
    await EditorExport.make(
      of: editor.content, with: editor.renderer, takenAt: editor.takenAt)
  }
}
