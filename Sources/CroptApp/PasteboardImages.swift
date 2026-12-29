import AppKit
import CroptCore
import ImageIO
import UniformTypeIdentifiers

/// The images that another app offers on the clipboard or in a drag.
///
/// Files come first: Finder adds a picture of the icon, and a file can say more than a picture made
/// from it. Links to a page or an image in the web are never followed.
@MainActor
extension NSPasteboard {
  /// The types that a drag may have when it holds an image.
  static var imageTypes: [PasteboardType] {
    [.fileURL] + imageDataTypes
      + NSFilePromiseReceiver.readableDraggedTypes.map(PasteboardType.init(_:))
  }

  /// The kinds of image files that Cropt can read from memory, with PNG first, because it loses
  /// nothing and is small.
  private static let imageDataTypes: [PasteboardType] = {
    let known = CGImageSourceCopyTypeIdentifiers() as? [String] ?? []
    let images = known.filter {
      UTType($0)?.conforms(to: .image) == true && $0 != UTType.png.identifier
    }
    return [.png] + images.map(PasteboardType.init(_:))
  }()

  /// Whether there is an image. It looks at the kinds of things there, and reads none of them.
  var hasImages: Bool {
    if hasFiles { return hasImageFiles }
    return !imageDataItems.isEmpty || !imagePromises.isEmpty
  }

  /// Everything there when at least one is an image, so that the user hears about the others too.
  /// None when there is no image.
  func incomingImages() -> [IncomingImage] {
    if hasFiles {
      guard hasImageFiles else { return [] }
      // This also makes the sandbox open the files.
      let files = readObjects(forClasses: [NSURL.self], options: Self.onlyFiles) as? [URL] ?? []
      return files.map(IncomingImage.file)
    }
    let (items, promises) = (imageDataItems, imagePromises)
    // Data needs no detour over the disk. But some apps give it for only one of several images.
    guard items.count < promises.count else {
      return items.compactMap { item, type in item.data(forType: type).map(IncomingImage.data) }
    }
    return promises.map { receiver in .promise { try await receiver.receiveFile(in: $0) } }
  }

  private static let onlyFiles: [ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]

  private var hasFiles: Bool {
    canReadObject(forClasses: [NSURL.self], options: Self.onlyFiles)
  }

  private var hasImageFiles: Bool {
    let options = Self.onlyFiles.merging(
      [.urlReadingContentsConformToTypes: [UTType.image.identifier]]) { $1 }
    return canReadObject(forClasses: [NSURL.self], options: options)
  }

  /// The things there with the data of an image, each with its best type.
  private var imageDataItems: [(NSPasteboardItem, PasteboardType)] {
    (pasteboardItems ?? []).compactMap { item in
      item.availableType(from: Self.imageDataTypes).map { (item, $0) }
    }
  }

  private var imagePromises: [NSFilePromiseReceiver] {
    let all = readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver]
    return (all ?? []).filter { $0.fileTypes.contains(where: Self.isImage) }
  }

  /// `type` is a type identifier, or in older apps the extension of a file name.
  private static func isImage(_ type: String) -> Bool {
    (UTType(type) ?? UTType(filenameExtension: type))?.conforms(to: .image) == true
  }
}

@MainActor
extension NSFilePromiseReceiver {
  /// Lets the other app write the file in `folder`. macOS wants the call during the drop.
  fileprivate func receiveFile(in folder: URL) async throws -> URL {
    // A stream, because older apps can write several files for one promise. Cropt takes the first.
    let files = AsyncThrowingStream<URL, any Error> { continuation in
      receivePromisedFiles(atDestination: folder, options: [:], operationQueue: OperationQueue()) {
        file, error in
        if error == nil { continuation.yield(file) }
        continuation.finish(throwing: error)
      }
    }
    for try await file in files { return file }
    throw CocoaError(.fileReadUnknown)
  }
}
