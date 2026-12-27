import Foundation

/// Saves Exports in the folder the user chose.
@MainActor
final class ExportSaver {
  private let folders: any SaveFolderAccessing
  private let settings: AppSettings
  private let clock: any Timekeeping
  private let messages: any MessagePresenting

  init(
    folders: any SaveFolderAccessing, settings: AppSettings, clock: any Timekeeping,
    messages: any MessagePresenting
  ) {
    self.folders = folders
    self.settings = settings
    self.clock = clock
    self.messages = messages
  }

  /// Saves `export` in a new file, and tells the user when it cannot. Returns whether it worked.
  ///
  /// Asks for the folder the first time, and again when the folder is gone.
  func save(_ export: Export) async -> Bool {
    var folder = settings[.saveFolder]
    while true {
      if folder == nil { folder = await chooseFolder() }
      guard let current = folder else { return false }
      do {
        let refreshed = try folders.refresh(current)
        if refreshed != current { settings[.saveFolder] = refreshed }
        try await write(export, in: refreshed)
        return true
      } catch SaveFolderError.unavailable {
        guard await messages.present(.saveFolderUnavailable(current)) else { return false }
        folder = nil
      } catch {
        _ = await messages.present(.saveFailed)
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

  /// The name the user's settings give `export`.
  func fileName(for export: Export) -> FileName {
    fileName(for: export.info.takenAt)
  }

  /// The name the user's settings give a Capture taken now.
  var exampleFileName: FileName {
    fileName(for: clock.now)
  }

  private func fileName(for date: Date) -> FileName {
    FileName(
      pattern: settings[.fileNamePattern], date: date, timeZone: clock.timeZone,
      fileExtension: settings[.imageFormat].fileExtension)
  }

  private func write(_ export: Export, in folder: SaveFolder) async throws(SaveFolderError) {
    let fileName = fileName(for: export)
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
