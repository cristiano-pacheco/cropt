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
  /// Whether macOS may offer what Cropt copied last to other devices, or `nil` before that. macOS
  /// has no way to ask a pasteboard.
  private(set) var isOfferedToOtherDevices: Bool?
  /// Whether macOS takes no image now.
  var refusesImages = false

  init() {
    realCount = real.changeCount
    guardRealPasteboard()
  }

  /// The image on the clipboard, or `nil`.
  var picture: Picture? { pasteboard.data(forType: .png).flatMap(Picture.init) }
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
    original = MethodReplacement.replace("clearContents", of: NSPasteboard.self, with: clear)
      .function(Clear.self)

    // It does not call `clearContents`, so it needs a guard of its own.
    typealias Prepare = @convention(c) (NSPasteboard, Selector, UInt) -> Int
    let prepareName = "prepareForNewContentsWithOptions:"
    var originalPrepare: Prepare?
    let prepare: @MainActor @convention(block) (NSPasteboard, UInt) -> Int = {
      [weak self] pasteboard, options in
      guard pasteboard.name != .general else {
        self?.wroteToReal = true
        return pasteboard.changeCount
      }
      if pasteboard.name == self?.pasteboard.name {
        self?.isOfferedToOtherDevices =
          !NSPasteboard.ContentsOptions(rawValue: options).contains(.currentHostOnly)
      }
      return originalPrepare?(pasteboard, NSSelectorFromString(prepareName), options) ?? 0
    }
    originalPrepare = MethodReplacement.replace(prepareName, of: NSPasteboard.self, with: prepare)
      .function(Prepare.self)

    typealias SetData = @convention(c) (NSPasteboard, Selector, NSData, NSString) -> Bool
    let setName = "setData:forType:"
    var originalSet: SetData?
    let set: @MainActor @convention(block) (NSPasteboard, NSData, NSString) -> Bool = {
      [weak self] pasteboard, data, type in
      if self?.refusesImages == true { return false }
      return originalSet?(pasteboard, NSSelectorFromString(setName), data, type) ?? false
    }
    originalSet = MethodReplacement.replace(setName, of: NSPasteboard.self, with: set)
      .function(SetData.self)

    // The older way to start a write. Nothing can be written without one of the three.
    typealias Declare = @convention(c) (NSPasteboard, Selector, NSArray, AnyObject?) -> Int
    let name = "declareTypes:owner:"
    var originalDeclare: Declare?
    let declare: @MainActor @convention(block) (NSPasteboard, NSArray, AnyObject?) -> Int = {
      [weak self] pasteboard, types, owner in
      guard pasteboard.name != .general else {
        self?.wroteToReal = true
        return pasteboard.changeCount
      }
      return originalDeclare?(pasteboard, NSSelectorFromString(name), types, owner) ?? 0
    }
    originalDeclare = MethodReplacement.replace(name, of: NSPasteboard.self, with: declare)
      .function(Declare.self)
  }

  /// Tries each way to write to the clipboard of this Mac. Returns whether it stayed as it was.
  func refusesRealWrites() -> Bool {
    let before = real.changeCount
    let ways: [() -> Void] = [
      { [real] in real.clearContents() },
      { [real] in real.prepareForNewContents(with: .currentHostOnly) },
      { [real] in real.declareTypes([.string], owner: nil) },
    ]
    return ways.allSatisfy { write in
      wroteToReal = false
      write()
      defer { wroteToReal = false }
      return wroteToReal && real.changeCount == before
    }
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
  /// The window of Cropt that is under the pointer in place of another app, or `nil`.
  weak var window: NSWindow?
  /// The files that other apps got, as they were at the drop.
  private(set) var pictures: [Picture] = []
  private(set) var files: [URL] = []
  /// How many drags started.
  private(set) var count = 0
  /// How long the main thread computed to start the last drag, in seconds. See
  /// `User.checkThatDragStartsAtOnce`.
  private(set) var secondsToStart: TimeInterval = 0

  /// Never released, because AppKit complains about sessions it did not start.
  private var sessions: [NSDraggingSession] = []
  private weak var application: TestApplication?

  init(application: TestApplication) {
    self.application = application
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
    secondsToStart = Computing.mainThreadTime - (application?.startOfEvent ?? 0)
    let session = NSDraggingSession()
    sessions.append(session)
    if let window {
      let drag = TestDrag(
        items.compactMap { $0.item as? any NSPasteboardWriting }, from: source as? NSView,
        allowing: source.draggingSession(session, sourceOperationMaskFor: .withinApplication))
      _ = drag.move(to: CGPoint(x: window.frame.midX, y: window.frame.midY), over: window)
      source.draggingSession?(session, endedAt: QuietMac.pointer, operation: drag.drop())
      return session
    }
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
    // The menus of AppKit and SwiftUI controls.
    let track:
      @MainActor @convention(block) (NSPopUpButtonCell, NSEvent, CGRect, NSView, Bool) -> Bool = {
        [weak self] cell, _, _, _, _ in
        self?.open(cell)
        return true
      }
    MethodReplacement.replace(
      "trackMouse:inRect:ofView:untilMouseUp:", of: NSPopUpButtonCell.self, with: track)
  }

  private func open(_ cell: NSPopUpButtonCell) {
    NotificationCenter.default.post(name: NSPopUpButtonCell.willPopUpNotification, object: cell)
    guard let menu = cell.menu else { return }
    // SwiftUI makes the items here, and AppKit has no public name for it.
    let willShow = NSSelectorFromString("popUpButtonCell:willShowMenu:")
    if let delegate = menu.delegate, delegate.responds(to: willShow) {
      _ = unsafe delegate.perform(willShow, with: cell, with: menu)
    }
    choose(from: menu)
  }

  private func choose(from menu: NSMenu) {
    menu.delegate?.menuNeedsUpdate?(menu)
    menu.update()
    menu.delegate?.menuWillOpen?(menu)
    defer { menu.delegate?.menuDidClose?(menu) }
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
  /// Does what a click on the item called `title` does. Returns what is wrong, or `nil`. An item in
  /// the menu beside another one is called "Recently Closed ▸ Clear Recently Closed".
  func choose(_ title: String) -> String? {
    let path = title.components(separatedBy: " ▸ ")
    if path.count == 2 {
      guard let submenu = items.first(where: { $0.title == path[0] })?.submenu else {
        return "the menu has no menu “\(path[0])”, only \(items.map(\.title))"
      }
      return submenu.choose(path[1])
    }
    guard let index = items.firstIndex(where: { $0.title == title }) else {
      return "the menu has no “\(title)”, only \(items.map(\.title).filter { !$0.isEmpty })"
    }
    guard items[index].isEnabled else { return "“\(title)” is disabled in the menu" }
    performActionForItem(at: index)
    return nil
  }
}
