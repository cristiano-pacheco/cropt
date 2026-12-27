import AppKit
import CroptCore

/// Lets the user choose a folder, remembers it across restarts and writes files in it.
///
/// The sandbox only opens a folder the user picked in the macOS panel. A security-scoped bookmark
/// is how macOS remembers that choice: data that gives the same access again later.
@MainActor
final class SaveFolders: SaveFolderAccessing {
  private let application: NSApplication

  init(application: NSApplication) {
    self.application = application
  }

  func chooseFolder(startingAt current: SaveFolder?) async throws(SaveFolderError) -> SaveFolder? {
    let panel = NSOpenPanel()
    panel.appearance = NSAppearance(named: .aqua)
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.message = "Choose where Cropt saves captures. It remembers this folder."
    panel.prompt = "Save Here"
    panel.directoryURL = current.map { URL(filePath: $0.path) } ?? Self.desktop
    // As in `MessageWindow`: Cropt can be started from any app, even a full-screen one.
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

    application.takeFocus()
    guard panel.runModal() == .OK, let folder = panel.url else { return nil }
    return try remember(folder)
  }

  func refresh(_ folder: SaveFolder) throws(SaveFolderError) -> SaveFolder {
    let (url, isStale) = try locate(folder)
    // macOS asks for a new bookmark after changes such as moving the folder.
    guard isStale || path(of: url) != folder.path else { return folder }
    guard url.startAccessingSecurityScopedResource() else { throw .unavailable }
    defer { url.stopAccessingSecurityScopedResource() }
    return try remember(url)
  }

  func write(
    _ data: Data, named name: String, in folder: SaveFolder
  ) async throws(SaveFolderError) {
    let (url, _) = try locate(folder)
    guard url.startAccessingSecurityScopedResource() else { throw .unavailable }
    defer { url.stopAccessingSecurityScopedResource() }
    try await Self.writeNewFile(data, at: url.appending(component: name))
  }

  /// The real Desktop. Inside the sandbox, macOS gives a link to it.
  private static var desktop: URL? {
    FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first?
      .resolvingSymlinksInPath()
  }

  private func remember(_ folder: URL) throws(SaveFolderError) -> SaveFolder {
    do {
      let bookmark = try folder.bookmarkData(options: .withSecurityScope)
      return SaveFolder(path: path(of: folder), bookmark: bookmark)
    } catch {
      throw .unavailable
    }
  }

  /// The path without the `/` that macOS puts after the name of a folder.
  private func path(of folder: URL) -> String {
    let path = folder.path(percentEncoded: false)
    return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
  }

  private func locate(_ folder: SaveFolder) throws(SaveFolderError) -> (url: URL, isStale: Bool) {
    var isStale = false
    guard
      let url = try? URL(
        resolvingBookmarkData: folder.bookmark,
        options: [.withSecurityScope, .withoutUI, .withoutMounting],
        bookmarkDataIsStale: &isStale),
      // A bookmark follows a deleted folder into the Trash. Nobody wants captures saved there.
      !url.pathComponents.contains(where: { $0 == ".Trash" || $0 == ".Trashes" })
    else { throw .unavailable }
    return (url, isStale)
  }

  /// Writes away from the main thread, because the folder can be on a slow disk.
  @concurrent
  private nonisolated static func writeNewFile(
    _ data: Data, at file: URL
  ) async throws(SaveFolderError) {
    do {
      // Creates the file only if the name is free, in one step, so nothing is ever replaced.
      try Data().write(to: file, options: .withoutOverwriting)
    } catch CocoaError.fileWriteFileExists {
      throw .nameTaken
    } catch CocoaError.fileNoSuchFile, CocoaError.fileWriteNoPermission,
      CocoaError.fileWriteVolumeReadOnly
    {
      throw .unavailable
    } catch {
      throw .failed
    }
    do {
      let handle = try FileHandle(forWritingTo: file)
      try handle.write(contentsOf: data)
      // A network folder may report a failed write only here.
      try handle.close()
    } catch {
      // Half an image is worse than none. This file is the one created above.
      try? FileManager.default.removeItem(at: file)
      throw .failed
    }
  }
}
