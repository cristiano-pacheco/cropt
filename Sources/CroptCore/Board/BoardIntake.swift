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
  private let clipboard: any ClipboardReading
  private let temporaryFiles: any TemporaryFileStoring
  private let messages: any MessagePresenting

  /// What came of one image.
  private struct Arrival {
    /// `nil` when it could not be read.
    var image: ImportedImage?
    /// The name of its file, if it has one.
    var name: String?
    /// Whether a file that another app wrote for Cropt is still there.
    var leavesFile = false
  }

  init(
    board: Board, window: any BoardPresenting, files: any ImageFileAccessing,
    clipboard: any ClipboardReading, temporaryFiles: any TemporaryFileStoring,
    messages: any MessagePresenting
  ) {
    self.board = board
    self.window = window
    self.files = files
    self.clipboard = clipboard
    self.temporaryFiles = temporaryFiles
    self.messages = messages
  }

  /// Lets the user choose files, and adds them.
  func chooseFiles() async {
    await add(await files.chooseImages().map(IncomingImage.file))
  }

  /// Adds what the user copied, or says that it is no image.
  func paste() async {
    let images = clipboard.readImages()
    guard !images.isEmpty else {
      _ = await messages.present(.nothingToPaste)
      return
    }
    await add(images)
  }

  /// Adds `incoming`, in this order. Tells the user which ones could not be read, after the others
  /// are there.
  func add(_ incoming: [IncomingImage]) async {
    guard !incoming.isEmpty else { return }
    board.arrivingImages += incoming.count
    // Together, so many large images do not wait for each other. Each one is read only once.
    // They start at once, because another app writes a promised file only during the drop.
    let tasks = incoming.map { image in Task.immediate { await receive(image) } }
    var arrivals: [Arrival] = []
    for task in tasks { arrivals.append(await task.value) }
    board.arrivingImages -= incoming.count
    let images = arrivals.compactMap(\.image)
    if !images.isEmpty { board.content.add(images) }
    let unreadable = arrivals.filter { $0.image == nil }
    if !unreadable.isEmpty {
      let names = unreadable.compactMap(\.name)
      _ = await messages.present(
        .unreadableImages(names, nameless: unreadable.count - names.count, others: images.count))
    }
    if arrivals.contains(where: \.leavesFile) {
      _ = await messages.present(.temporaryFileNotDeleted)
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

  private func receive(_ incoming: IncomingImage) async -> Arrival {
    switch incoming {
    case .file(let file):
      Arrival(image: await image(in: file), name: file.lastPathComponent)
    case .data(let data):
      Arrival(image: await ImportedImage(decoding: data))
    case .promise(let write):
      await receive(from: write)
    }
  }

  private func image(in file: URL) async -> ImportedImage? {
    guard let data = try? await files.read(file) else { return nil }
    return await ImportedImage(decoding: data)
  }

  /// Lets another app write a file, and deletes it as soon as it was read.
  private func receive(from write: @MainActor (URL) async throws -> URL) async -> Arrival {
    // Without a folder, nothing can arrive. The message is that of any image that cannot be read.
    guard let folder = try? temporaryFiles.makeFolder() else { return Arrival() }
    var arrival = Arrival()
    if let file = try? await write(folder) {
      arrival = Arrival(image: await image(in: file), name: file.lastPathComponent)
    }
    do { try temporaryFiles.removeFolder(folder) } catch { arrival.leavesFile = true }
    return arrival
  }
}
