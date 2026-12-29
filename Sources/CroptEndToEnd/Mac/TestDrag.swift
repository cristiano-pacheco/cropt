import AppKit

/// A drag that the user holds over a window of Cropt.
///
/// A real drag follows the real pointer and has the only drag pasteboard of the Mac, so this takes
/// its place.
@MainActor
final class TestDrag: NSObject, @MainActor NSDraggingInfo {
  /// A drag that says what it holds only when somebody asks.
  let draggingPasteboard = NSPasteboard(
    name: NSPasteboard.Name("cropt-e2e-drag-\(UUID().uuidString)"))
  /// The view of Cropt in which the drag began, or `nil` when it comes from another app.
  let draggingSource: Any?
  let draggingSourceOperationMask: NSDragOperation
  private(set) var draggingLocation = CGPoint.zero
  private(set) weak var draggingDestinationWindow: NSWindow?
  /// The view under the pointer that wants this kind of drag.
  private weak var destination: NSView?

  /// Holds `objects`, as another app gives them, such as `NSURL` for a file.
  init(
    _ objects: [any NSPasteboardWriting], from source: NSView? = nil,
    allowing operations: NSDragOperation = [.copy, .generic, .link]
  ) {
    draggingSource = source
    draggingSourceOperationMask = operations
    super.init()
    draggingPasteboard.clearContents()
    draggingPasteboard.writeObjects(objects)
  }

  /// Moves over `point` of the screen, in `window`. Returns whether the window takes the drop.
  func move(to point: CGPoint, over window: NSWindow) -> Bool {
    draggingDestinationWindow = window
    draggingLocation = window.convertPoint(fromScreen: point)
    let types = Set(draggingPasteboard.types ?? [])
    var view = unsafe window.contentView?.superview?.hitTest(draggingLocation)
    while let candidate = view, types.isDisjoint(with: candidate.registeredDraggedTypes) {
      view = unsafe candidate.superview
    }
    if view !== destination {
      destination?.draggingExited(self)
      destination = view
      _ = view?.draggingEntered(self)
    }
    return view.map { !answer(of: $0).isEmpty } ?? false
  }

  /// What `view` would do, as far as the source of the drag allows it.
  private func answer(of view: NSView) -> NSDragOperation {
    view.draggingUpdated(self).intersection(draggingSourceOperationMask)
  }

  /// Lets go, and returns what the window did. A window that does not take the drop is not asked, as
  /// on a real Mac.
  @discardableResult
  func drop() -> NSDragOperation {
    defer { draggingPasteboard.releaseGlobally() }
    guard let destination else { return [] }
    var result = answer(of: destination)
    if result.isEmpty {
      destination.draggingExited(self)
    } else if destination.prepareForDragOperation(self), destination.performDragOperation(self) {
      destination.concludeDragOperation(self)
    } else {
      result = []
    }
    destination.draggingEnded(self)
    return result
  }

  /// Leaves the window without a drop.
  func leave() {
    destination?.draggingExited(self)
    destination?.draggingEnded(self)
    destination = nil
    draggingPasteboard.releaseGlobally()
  }

  // MARK: What Cropt does not use

  var draggedImageLocation: CGPoint { draggingLocation }
  var draggedImage: NSImage? { nil }
  let draggingSequenceNumber = 1
  var draggingFormation = NSDraggingFormation.default
  var animatesToDestination = false
  var numberOfValidItemsForDrop = 1
  var springLoadingHighlight: NSSpringLoadingHighlight { .none }
  func slideDraggedImage(to screenPoint: CGPoint) {}
  func enumerateDraggingItems(
    options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
    searchOptions: [NSPasteboard.ReadingOptionKey: Any],
    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
  ) {}
  func resetSpringLoading() {}
}

/// Files that another app promised. Their app writes them when macOS asks, which needs a real drag,
/// so this takes the place of that call.
@MainActor
final class TestPromises {
  /// What the other app writes, by the type it promised. It fails when there is nothing.
  var files: [String: (name: String, data: Data)] = [:]
  /// Where Cropt wanted the files.
  private(set) var folders: [URL] = []

  init() {
    typealias Reader = @convention(block) (NSURL, NSError?) -> Void
    let receive:
      @MainActor @convention(block) (
        NSFilePromiseReceiver, NSURL, NSDictionary, OperationQueue, @escaping Reader
      ) -> Void = { [weak self] receiver, folder, _, _, reader in
        self?.write(receiver.fileTypes, in: folder as URL, reader)
      }
    MethodReplacement.replace(
      "receivePromisedFilesAtDestination:options:operationQueue:reader:",
      of: NSFilePromiseReceiver.self, with: receive)
  }

  private func write(
    _ types: [String], in folder: URL, _ reader: (NSURL, NSError?) -> Void
  ) {
    folders.append(folder)
    do {
      guard let promised = types.lazy.compactMap({ self.files[$0] }).first else {
        throw CocoaError(.fileWriteUnknown)
      }
      let file = folder.appending(component: promised.name)
      try promised.data.write(to: file)
      reader(file as NSURL, nil)
    } catch {
      reader(folder as NSURL, error as NSError)
    }
  }
}
