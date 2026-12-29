import Foundation

/// Saves Exports in the folder the user chose.
@MainActor
final class ExportSaver {
  private let folders: any SaveFolderAccessing
  private let settings: AppSettings
  private let names: ExportNames
  private let messages: any MessagePresenting
  private let kept: KeptImages

  init(
    folders: any SaveFolderAccessing, settings: AppSettings, names: ExportNames,
    messages: any MessagePresenting, kept: KeptImages
  ) {
    self.folders = folders
    self.settings = settings
    self.names = names
    self.messages = messages
    self.kept = kept
  }

  /// Saves `export`, which comes from `source`, in a new file, and tells the user when it cannot or when there is nothing.
  /// Returns whether it worked.
  ///
  /// Asks for the folder the first time, and again when the folder is gone.
  func save(_ export: Export?, from source: ExportSource) async -> Bool {
    guard let export else {
      _ = await messages.present(.saveFailed(source))
      return false
    }
    var folder = settings[.saveFolder]
    while true {
      if folder == nil { folder = await chooseFolder() }
      guard let current = folder else { return false }
      do {
        let refreshed = try folders.refresh(current)
        if refreshed != current { settings[.saveFolder] = refreshed }
        try await write(export, in: refreshed)
        kept.insert(export.id)
        return true
      } catch SaveFolderError.unavailable {
        guard await messages.present(.saveFolderUnavailable(current, for: source)) else {
          return false
        }
        folder = nil
      } catch {
        _ = await messages.present(.saveFailed(source))
        return false
      }
    }
  }

  /// Asks the user for the folder and remembers it. Returns `nil` when the user cancels.
  func chooseFolder() async -> SaveFolder? {
    while true {
      do {
        guard let folder = try await folders.chooseFolder(startingAt: settings[.saveFolder]) else {
          return nil
        }
        settings[.saveFolder] = folder
        return folder
      } catch {
        guard await messages.present(.saveFolderRefused) else { return nil }
      }
    }
  }

  private func write(_ export: Export, in folder: SaveFolder) async throws(SaveFolderError) {
    let fileName = names.fileName(for: export.info)
    guard let data = await export.dataInBackground(with: settings.exportOptions) else {
      throw .failed
    }
    for copy in 1...Self.mostCopies {
      do {
        return try await folders.write(data, named: fileName.numbered(copy), in: folder)
      } catch SaveFolderError.nameTaken {
        continue
      }
    }
    throw .failed
  }

  /// How many files may share one name before Cropt gives up.
  private static let mostCopies = 10_000
}
