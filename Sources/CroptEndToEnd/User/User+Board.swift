import AppKit
import ImageIO

@testable import CroptApp
@testable import CroptCore

extension User {
  /// Opens the Board from the menu bar.
  func openBoard(file: String = #fileID, line: Int = #line) async throws -> NSWindow {
    try await chooseFromMenuBar("Open Board", file: file, line: line)
    return try await window("Board", file: file, line: line)
  }

  /// Chooses `names` in the panel of the Add button, and waits until the Board has `count` images.
  func addToBoard(
    _ names: [String], in board: NSWindow, count: Int, file: String = #fileID, line: Int = #line
  ) async throws {
    mac.imageFiles.choice = names
    let isEmpty = board.controls.contains { $0.isCalled("Add Images…") }
    try await click(isEmpty ? "Add Images…" : "Add Images", in: board, file: file, line: line)
    try await wait(for: "\(count) images on the Board", file: file, line: line) {
      board.imagesOnBoard.count == count
    }
  }

  /// Puts a picture on the disk of the user, as an app that knows the resolution writes it.
  func writeImage(_ picture: Picture, as name: String, pixelsPerPoint: CGFloat) throws {
    let data = try imageFile(picture, pixelsPerPoint: pixelsPerPoint)
    try data.write(to: mac.imageFiles.folder.appending(component: name))
  }

  /// A PNG file with `picture`, as an app that knows the resolution writes it.
  func imageFile(_ picture: Picture, pixelsPerPoint: CGFloat) throws -> Data {
    let data = NSMutableData()
    guard let image = picture.image,
      let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
    else { throw Failure("macOS cannot write a PNG") }
    let facts: [CFString: Any] = [
      kCGImagePropertyDPIWidth: 72 * pixelsPerPoint, kCGImagePropertyDPIHeight: 72 * pixelsPerPoint,
    ]
    CGImageDestinationAddImage(destination, image, facts as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
      throw Failure("macOS cannot write a PNG")
    }
    return data as Data
  }
}

extension NSWindow {
  /// The images that VoiceOver finds on the Board, from the first to the last.
  var imagesOnBoard: [Control] { controls.filter { $0.name.hasPrefix("Image ") } }
}
