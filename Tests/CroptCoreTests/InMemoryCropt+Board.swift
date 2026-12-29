import CoreGraphics
import CroptCore
import Foundation
import Testing

extension InMemoryCropt {
  /// Chooses `files` in the panel of the Add button, from left to right.
  func addToBoard(_ files: [(name: String, data: Data)]) async {
    for file in files { imageFiles.files[file.name] = file.data }
    imageFiles.choice = files.map(\.name)
    await controller.perform(.add)
  }

  /// Puts `images` on the Board as PNG files, from left to right.
  func addToBoard(_ images: [ImageFile]) async throws {
    let known = imageFiles.files.count
    await addToBoard(
      try images.enumerated().map { ("Image \(known + $0 + 1).png", try $1.data()) })
  }

  /// Copies the Board and reads the clipboard, as the app that pastes would.
  func copyBoard() async throws -> CGImage {
    await controller.perform(.copy)
    return try KnownImage.decode(try #require(clipboard.png))
  }
}
