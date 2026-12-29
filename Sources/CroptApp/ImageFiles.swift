import AppKit
import CroptCore
import UniformTypeIdentifiers

/// Lets the user choose images, and reads them. The sandbox opens only what the user chose, until
/// Cropt quits.
@MainActor
final class ImageFiles: ImageFileAccessing {
  private let application: NSApplication

  init(application: NSApplication) {
    self.application = application
  }

  func chooseImages() async -> [URL] {
    let panel = NSOpenPanel()
    panel.appearance = NSAppearance(named: .aqua)
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    panel.allowedContentTypes = [.image]
    panel.message = "Choose images to add to the Board."
    panel.prompt = "Add"
    // As in `SaveFolders`: another app can be in full screen.
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    application.takeFocus()
    return panel.runModal() == .OK ? panel.urls : []
  }

  func read(_ file: URL) async throws -> Data {
    try await Self.contents(of: file)
  }

  /// Copies all of `file` into memory, so nothing that happens to it later matters. The disk can be
  /// slow, so this is away from the main thread.
  @concurrent
  nonisolated static func contents(of file: URL) async throws -> Data {
    try Data(contentsOf: file)
  }
}
