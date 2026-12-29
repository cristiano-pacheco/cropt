import AppKit
import CroptCore

/// One kind of thing that the user can drop on the Board.
@MainActor
struct BoardDrop {
  /// What a drag has on its pasteboard when it may be this.
  let types: [NSPasteboard.PasteboardType]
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
}

/// Holds everything in the window of the Board, and takes what the user drops anywhere on it.
@MainActor
final class BoardDropTarget: NSView {
  /// What the Board takes. The first one that wants a drag gets it.
  private let drops: [BoardDrop]
  /// Called when a drag that the Board takes arrives, and when it leaves or ends.
  var isTargetedChanged: (Bool) -> Void = { _ in }
  private var isTargeted = false {
    didSet { if isTargeted != oldValue { isTargetedChanged(isTargeted) } }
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

  private func action(for drag: any NSDraggingInfo) -> (() -> Void)? {
    guard drag.draggingSourceOperationMask.contains(.copy), !isFromHere(drag) else { return nil }
    for drop in drops {
      if let action = drop.action(drag) { return action }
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
    isTargeted = action(for: sender) != nil
    return isTargeted ? .copy : []
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    isTargeted ? .copy : []
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) { isTargeted = false }

  override func draggingEnded(_ sender: any NSDraggingInfo) { isTargeted = false }

  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    isTargeted = false
    guard let action = action(for: sender) else { return false }
    action()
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
