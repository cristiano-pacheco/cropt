import AppKit
import ImageIO

@testable import CroptCore

extension User {
  /// Waits until there are `number` saved files, and reads the newest.
  func savedPicture(
    number: Int = 1, file: String = #fileID, line: Int = #line
  ) async throws -> Picture {
    try await wait(for: "\(number) saved files", file: file, line: line) {
      try mac.folder.files.count == number
    }
    return try Picture(contentsOf: try mac.folder.takeNewFile())
  }

  /// Waits for an image on the clipboard.
  func copiedPicture(file: String = #fileID, line: Int = #line) async throws -> Picture {
    try await find("an image on the clipboard", file: file, line: line) { mac.clipboard.picture }
  }

  /// Checks that Cropt made the JPG before the drag, and not while the main thread, and with it
  /// everything on screen, waits. Call it once the pointer is over the control called `name`.
  ///
  /// It counts what the main thread computes, so a busy Mac changes nothing.
  func checkThatDragStartsAtOnce(
    _ name: String, of window: NSWindow, showing picture: Picture, file: String = #fileID,
    line: Int = #line
  ) async throws {
    guard let png = picture.image?.encoded(as: .png) else {
      throw Failure("macOS cannot make a PNG of the picture")
    }
    // What the main thread would do now, had nobody prepared the file.
    let start = Computing.mainThreadTime
    guard let source = CGImageSourceCreateWithData(png as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      image.encoded(as: .jpg) != nil
    else { throw Failure("macOS cannot make a JPG of the picture") }
    let encoding = Computing.mainThreadTime - start
    try await waitUntilBackgroundRests(file: file, line: line)
    try await dragOut(name, of: window, file: file, line: line)
    let starting = mac.drops.secondsToStart
    guard starting < encoding / 2 else {
      throw Failure(
        "starting the drag took \(starting) s on the main thread, and making the image takes "
          + "\(encoding) s, so it was not ready", file: file, line: line)
    }
  }

  /// Waits until nothing goes on away from the main thread. Use it only for work whose end nothing
  /// shows, and wait for the result of everything else.
  func waitUntilBackgroundRests(file: String = #fileID, line: Int = #line) async throws {
    var quietChecks = 0
    try await wait(for: "the work in the background to end", file: file, line: line) {
      // Work can move from one thread to another, so one look is not enough.
      quietChecks = Computing.isBackgroundBusy ? 0 : quietChecks + 1
      return quietChecks == 5
    }
  }
}
