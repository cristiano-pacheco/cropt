import AppKit

/// A clipboard of the test's own.
@MainActor
final class TestClipboard {
  /// Not `withUniqueName`: it gives two processes that start together the same name, and then each
  /// finds the image of the other.
  let pasteboard = NSPasteboard(name: NSPasteboard.Name("cropt-e2e-\(UUID().uuidString)"))
  /// The clipboard of the person at this Mac.
  private let real = NSPasteboard.general
  private let realCount: Int
  private var wroteToReal = false

  init() {
    realCount = real.changeCount
    guardRealPasteboard()
  }

  /// The image on the clipboard, or `nil`.
  var picture: Picture? { pasteboard.data(forType: .png).flatMap(Picture.init) }
  /// The file on the clipboard, or `nil`.
  var file: URL? {
    pasteboard.readObjects(forClasses: [NSURL.self])?.first.flatMap { $0 as? URL }
  }
  var text: String? { pasteboard.string(forType: .string) }

  func release() { pasteboard.releaseGlobally() }

  /// Text views write to the general pasteboard by themselves. They get the one of the test, and a
  /// write to the real one is remembered instead of done.
  private func guardRealPasteboard() {
    let own = pasteboard
    let general: @convention(block) (AnyClass) -> NSPasteboard = { _ in own }
    MethodReplacement.replaceStatic("generalPasteboard", of: NSPasteboard.self, with: general)

    typealias Clear = @convention(c) (NSPasteboard, Selector) -> Int
    var original: Clear?
    let clear: @MainActor @convention(block) (NSPasteboard) -> Int = { [weak self] pasteboard in
      guard pasteboard.name != .general else {
        self?.wroteToReal = true
        return pasteboard.changeCount
      }
      return original?(pasteboard, NSSelectorFromString("clearContents")) ?? 0
    }
    // Nothing can be written to a pasteboard without clearing it first.
    original = MethodReplacement.replace("clearContents", of: NSPasteboard.self, with: clear)
      .function(Clear.self)
  }

  enum RealClipboard {
    case untouched
    /// Something else on this Mac copied during the test, such as the person who uses it.
    case changedByOthers
    case changedByCropt
  }

  var realClipboard: RealClipboard {
    if wroteToReal { return .changedByCropt }
    return real.changeCount == realCount ? .untouched : .changedByOthers
  }
}

/// Where the user drops what is dragged out of Cropt.
///
/// A real drag follows the real pointer, so this takes its place.
@MainActor
final class TestDrops {
  /// Whether the app under the pointer takes the file.
  var areAccepted = true
  /// The files that other apps got, as they were at the drop.
  private(set) var pictures: [Picture] = []
  private(set) var files: [URL] = []
  /// How many drags started.
  private(set) var count = 0

  init() {
    let begin:
      @MainActor @convention(block) (NSView, NSArray, NSEvent, any NSDraggingSource) ->
        NSDraggingSession = {
          [weak self] _, items, _, source in
          self?.drag(items as? [NSDraggingItem] ?? [], from: source) ?? NSDraggingSession()
        }
    MethodReplacement.replace(
      "beginDraggingSessionWithItems:event:source:", of: NSView.self, with: begin)
  }

  private func drag(
    _ items: [NSDraggingItem], from source: any NSDraggingSource
  ) -> NSDraggingSession {
    count += 1
    let session = NSDraggingSession()
    let allowed = source.draggingSession(session, sourceOperationMaskFor: .outsideApplication)
    let isTaken = areAccepted && allowed.contains(.copy)
    if isTaken {
      let new = items.compactMap { $0.item as? URL }
      files += new
      pictures += new.compactMap { try? Picture(contentsOf: $0) }
    }
    source.draggingSession?(session, endedAt: QuietMac.pointer, operation: isTaken ? .copy : [])
    return session
  }
}

/// Chooses from the menus that Cropt opens at the pointer.
///
/// A real menu follows the real pointer until it closes, so this takes its place.
@MainActor
final class TestMenus {
  /// The title of what the user will choose from the next menu.
  var choice: String?
  /// What went wrong, in words.
  private(set) var problem: String?

  init() {
    let popUp: @MainActor @convention(block) (NSMenu, NSMenuItem?, CGPoint, NSView?) -> Bool = {
      [weak self] menu, _, _, _ in
      self?.choose(from: menu)
      return true
    }
    MethodReplacement.replace(
      "popUpMenuPositioningItem:atLocation:inView:", of: NSMenu.self, with: popUp)
    let context: @MainActor @convention(block) (AnyClass, NSMenu, NSEvent, NSView) -> Void = {
      [weak self] _, menu, _, _ in self?.choose(from: menu)
    }
    MethodReplacement.replaceStatic(
      "popUpContextMenu:withEvent:forView:", of: NSMenu.self, with: context)
  }

  private func choose(from menu: NSMenu) {
    menu.delegate?.menuNeedsUpdate?(menu)
    menu.update()
    let titles = menu.items.map(\.title).filter { !$0.isEmpty }
    guard let choice else {
      problem = "a menu opened that the scenario did not expect: \(titles)"
      return
    }
    self.choice = nil
    problem = menu.choose(choice)
  }
}

extension NSMenu {
  /// Does what a click on the item called `title` does. Returns what is wrong, or `nil`.
  func choose(_ title: String) -> String? {
    guard let index = items.firstIndex(where: { $0.title == title }) else {
      return "the menu has no “\(title)”, only \(items.map(\.title).filter { !$0.isEmpty })"
    }
    guard items[index].isEnabled else { return "“\(title)” is disabled in the menu" }
    performActionForItem(at: index)
    return nil
  }
}
