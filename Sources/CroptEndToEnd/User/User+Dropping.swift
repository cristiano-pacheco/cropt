import AppKit
import Synchronization

extension User {
  /// Holds `drag` over the middle of `window`. Returns whether the window takes it.
  func hold(_ drag: TestDrag, over window: NSWindow) async -> Bool {
    step("hold something over “\(window.title)”")
    let isTaken = drag.move(to: CGPoint(x: window.frame.midX, y: window.frame.midY), over: window)
    await settle()
    return isTaken
  }

  /// Drops `drag` on the middle of `window`.
  func drop(
    _ drag: TestDrag, on window: NSWindow, file: String = #fileID, line: Int = #line
  ) async throws {
    let isTaken = await hold(drag, over: window)
    try check(isTaken, "“\(window.title)” takes the drop", file: file, line: line)
    drag.drop()
    await settle()
  }

  /// The files called `names` in the folder of the user, as Finder drags or copies them.
  func files(_ names: String...) -> [any NSPasteboardWriting] {
    names.map { mac.imageFiles.folder.appending(component: $0) as NSURL }
  }

  /// Puts `objects` on the clipboard, as another app does when the user copies there.
  func copyInAnotherApp(_ objects: [any NSPasteboardWriting]) {
    step("copy something in another app")
    mac.clipboard.pasteboard.clearContents()
    mac.clipboard.pasteboard.writeObjects(objects)
  }
}

/// Image data that another app has ready, but gives only when somebody reads it.
final class LazyImage: NSObject, NSPasteboardItemDataProvider {
  private let data: Data
  private let reads = Mutex(0)
  var timesRead: Int { reads.withLock { $0 } }

  init(_ data: Data) { self.data = data }

  /// As it goes on a pasteboard.
  func item(as type: NSPasteboard.PasteboardType = .png) -> NSPasteboardItem {
    let item = NSPasteboardItem()
    item.setDataProvider(self, forTypes: [type])
    return item
  }

  func pasteboard(
    _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
    provideDataForType type: NSPasteboard.PasteboardType
  ) {
    reads.withLock { $0 += 1 }
    item.setData(data, forType: type)
  }
}
