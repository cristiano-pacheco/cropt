import CoreGraphics
import CroptCore
import Foundation
import Testing

/// The ways an image leaves Cropt. The Export options apply equally to all of them.
enum WayOut: CaseIterable {
  case copyThumbnail, saveThumbnail, dragThumbnail
  case copyEditor, saveEditor, dragEditor

  /// Takes the newest Capture out this way, and returns what the other app gets.
  @MainActor
  func data(from cropt: InMemoryCropt, disk: InMemoryTemporaryFiles) async throws -> Data {
    let controller = cropt.controller
    let id = try #require(cropt.quickAccess.thumbnails.last?.id)
    cropt.saveFolders.files = [:]
    switch self {
    case .copyThumbnail:
      await controller.perform(.copy, on: id)
      return try #require(cropt.clipboard.png)
    case .saveThumbnail:
      await controller.perform(.save, on: id)
      return try #require(cropt.saveFolders.files.values.first)
    case .dragThumbnail:
      let file = try #require(controller.fileForDragging(id))
      return try #require(disk.files[file])
    case .copyEditor, .saveEditor, .dragEditor:
      let editor = try await cropt.editNewestThumbnail()
      if self == .copyEditor {
        await controller.perform(.copy, in: editor)
        return try #require(cropt.clipboard.png)
      }
      if self == .saveEditor {
        await controller.perform(.save, in: editor)
        return try #require(cropt.saveFolders.files.values.first)
      }
      await controller.prepareForDragging(from: editor)
      let file = try #require(controller.fileForDragging(from: editor))
      return try #require(disk.files[file])
    }
  }
}
