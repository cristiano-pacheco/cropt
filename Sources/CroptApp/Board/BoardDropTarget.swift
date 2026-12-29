import AppKit
import CroptCore

/// One kind of thing that the user can drop on the Board.
@MainActor
struct BoardDrop {
  /// What a drag has on its pasteboard when it may be this.
  let types: [NSPasteboard.PasteboardType]
  /// What the Board does with it. Whoever is dragged from has to allow this.
  var operation = NSDragOperation.copy
  /// Returns what the drop will do, or `nil` when the drag holds nothing for the Board. It runs as
  /// soon as the pointer arrives, so it must not read the content yet.
  let action: (any NSDraggingInfo) -> (() -> Void)?

  /// Images from Finder or from another app.
  static func images(_ drop: @escaping ([IncomingImage]) -> Void) -> Self {
    Self(types: NSPasteboard.imageTypes) { drag in
      let pasteboard = drag.draggingPasteboard
      return pasteboard.hasImages ? { drop(pasteboard.incomingImages()) } : nil
    }
  }

  /// A Capture from its Thumbnail or Editor. The Board never reads the file of the drag, because
  /// the user's Export options changed it.
  static func captures(_ drop: @escaping (Thumbnail.ID) -> Void) -> Self {
    Self(types: [.fileURL], operation: .boardDrop) { drag in
      (drag.draggingSource as? DraggableImage)?.capture.map { capture in { drop(capture) } }
    }
  }
}

/// Holds everything in the window of the Board, and takes what the user drops anywhere on it.
@MainActor
final class BoardDropTarget: NSView {
  /// What the Board takes. The first one that wants a drag gets it.
  private let drops: [BoardDrop]
  /// Called when a drag that the Board takes arrives, and when it leaves or ends.
  var isTargetedChanged: (Bool) -> Void = { _ in }
  /// What the Board would do with the drag over it now, or nothing.
  private var operation: NSDragOperation = [] {
    didSet { if operation.isEmpty != oldValue.isEmpty { isTargetedChanged(!operation.isEmpty) } }
  }

  init(_ drops: [BoardDrop]) {
    self.drops = drops
    super.init(frame: .zero)
    registerForDraggedTypes(drops.flatMap(\.types))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("BoardDropTarget is only created in code")
  }

  private func match(
    for drag: any NSDraggingInfo
  ) -> (operation: NSDragOperation, action: () -> Void)? {
    guard !isFromHere(drag) else { return nil }
    for drop in drops where drag.draggingSourceOperationMask.contains(drop.operation) {
      if let action = drop.action(drag) { return (drop.operation, action) }
    }
    return nil
  }

  /// Whether the drag began in this window, as that of the finished image does. The Board must not
  /// get a picture of itself.
  private func isFromHere(_ drag: any NSDraggingInfo) -> Bool {
    guard let source = drag.draggingSource as? NSView else { return false }
    return unsafe source.window === window
  }

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    operation = match(for: sender)?.operation ?? []
    return operation
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    operation
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) { operation = [] }

  override func draggingEnded(_ sender: any NSDraggingInfo) { operation = [] }

  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    operation = []
    guard let match = match(for: sender) else { return false }
    match.action()
    return true
  }
}

/// The line around the images that says the Board takes what the user holds over it.
@MainActor
final class BoardDropFrame: NSView {
  init() {
    super.init(frame: .zero)
    wantsLayer = true
    layer?.borderColor = DesignColor.accent.nsColor.cgColor
    layer?.borderWidth = Metrics.dropFrame
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("BoardDropFrame is only created in code")
  }

  /// Clicks go to what lies beneath.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
