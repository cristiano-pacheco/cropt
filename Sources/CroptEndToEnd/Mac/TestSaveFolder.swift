import CroptCore
import Foundation

/// The folder where the user saves.
@MainActor
final class TestSaveFolder: SaveFolderAccessing {
  private let url: URL
  private let application: TestApplication
  /// Whether the panel stays open until `closePanel`. Otherwise the user chooses at once.
  var keepsPanelOpen = false
  private var panel: CheckedContinuation<Void, Never>?
  /// How many times Cropt asked for a folder.
  private(set) var timesAsked = 0
  /// What the disk says to the next writes, or `nil` when they work.
  var failure: SaveFolderError?
  /// The files that `takeNewFile` gave already.
  private var known: Set<URL> = []

  init(_ url: URL, application: TestApplication) throws {
    self.url = url
    self.application = application
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  /// The saved files, by name.
  var files: [URL] {
    get throws {
      try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
  }

  /// The one file that was saved since the last call.
  func takeNewFile() throws -> URL {
    let new = try files.filter { !known.contains($0) }
    guard let file = new.first, new.count == 1 else {
      throw Failure("there are \(new.count) new files")
    }
    known.insert(file)
    return file
  }

  func chooseFolder(startingAt current: SaveFolder?) async throws(SaveFolderError) -> SaveFolder? {
    timesAsked += 1
    if keepsPanelOpen {
      application.hasOpenQuestion = true
      await withCheckedContinuation { panel = $0 }
      application.hasOpenQuestion = false
    }
    return SaveFolder(path: url.path(percentEncoded: false), bookmark: Data())
  }

  var isPanelOpen: Bool { panel != nil }

  /// Chooses the folder in the panel that is open.
  func closePanel() {
    panel?.resume()
    panel = nil
  }

  func refresh(_ folder: SaveFolder) throws(SaveFolderError) -> SaveFolder {
    if let failure { throw failure }
    return folder
  }

  func write(
    _ data: Data, named name: String, in folder: SaveFolder
  ) async throws(SaveFolderError) {
    if let failure { throw failure }
    do {
      // The name shows up only when the whole file is there, so no scenario reads half of it.
      let part = url.deletingLastPathComponent().appending(component: UUID().uuidString)
      try data.write(to: part)
      try FileManager.default.moveItem(at: part, to: url.appending(component: name))
    } catch CocoaError.fileWriteFileExists {
      throw .nameTaken
    } catch {
      throw .failed
    }
  }
}
