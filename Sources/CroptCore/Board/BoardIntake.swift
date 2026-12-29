import Foundation

/// What Cropt needs from macOS to read images that the user has as files.
@MainActor
public protocol ImageFileAccessing: AnyObject {
  /// Asks the user for one or more image files. Returns none when the user cancels.
  func chooseImages() async -> [URL]
  /// Reads all of `file` into memory, away from the main thread.
  func read(_ file: URL) async throws -> Data
}

/// Brings images to the Board.
@MainActor
final class BoardIntake {
  private let board: Board
  private let window: any BoardPresenting
  private let files: any ImageFileAccessing
  private let messages: any MessagePresenting

  init(
    board: Board, window: any BoardPresenting, files: any ImageFileAccessing,
    messages: any MessagePresenting
  ) {
    self.board = board
    self.window = window
    self.files = files
    self.messages = messages
  }

  /// Lets the user choose files, and adds them.
  func chooseFiles() async {
    await add(await files.chooseImages())
  }

  /// Adds the images in `urls`, in this order. Tells the user which ones could not be read, after
  /// the others are there.
  func add(_ urls: [URL]) async {
    guard !urls.isEmpty else { return }
    board.arrivingImages += urls.count
    // Together, so many large images do not wait for each other. Each file is read only once.
    let tasks = urls.map { url in
      Task { () -> ImportedImage? in
        guard let data = try? await files.read(url) else { return nil }
        return await ImportedImage(decoding: data)
      }
    }
    var images: [ImportedImage] = []
    var unreadable: [String] = []
    for (url, task) in zip(urls, tasks) {
      if let image = await task.value {
        images.append(image)
      } else {
        unreadable.append(url.lastPathComponent)
      }
    }
    board.arrivingImages -= urls.count
    if !images.isEmpty { board.content.add(images) }
    if !unreadable.isEmpty {
      _ = await messages.present(.unreadableImages(unreadable, others: images.count))
    }
  }

  /// Opens the Board and adds flat copies of `captures`, in this order and all at once.
  func add(_ captures: [CurrentImage]) async {
    guard !captures.isEmpty else { return }
    window.show(board)
    board.arrivingImages += captures.count
    let tasks = captures.map { capture in Task { await ImportedImage(flattening: capture) } }
    var images: [ImportedImage] = []
    for task in tasks {
      if let image = await task.value { images.append(image) }
    }
    board.arrivingImages -= captures.count
    if !images.isEmpty { board.content.add(images) }
    let missing = captures.count - images.count
    if missing > 0 { _ = await messages.present(.capturesNotAdded(missing, others: images.count)) }
  }
}
