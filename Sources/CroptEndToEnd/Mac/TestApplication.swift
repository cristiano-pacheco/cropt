import AppKit

/// An application that gets its events from the test instead of from macOS.
///
/// `postEvent` cannot be used: AppKit sends a posted mouse event through the window server, which
/// changes its place in every window that is not in the top left corner of the screen.
@objc(TestApplication)
final class TestApplication: NSApplication {
  /// What the user does next. The place is on the screen, because the window can move before the
  /// event arrives.
  struct UserEvent {
    let type: NSEvent.EventType
    let make: () -> NSEvent?
    /// Where the pointer is from then on, or `nil` when the event does not move it.
    var pointer: CGPoint?
  }

  /// Called each time the application has nothing left to do.
  var whenIdle: (() -> Void)?
  /// Whether a question is open. A real one is a modal window.
  var hasOpenQuestion = false
  private(set) var hasQuit = false
  private var pending: [UserEvent] = []
  private var current: NSEvent?
  private var quitting: ((Bool) -> Void)?
  private lazy var questionWindow = NSWindow()

  private static let userEvents: Set<NSEvent.EventType> = [
    .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp,
    .rightMouseDragged, .otherMouseDown, .otherMouseUp, .otherMouseDragged, .mouseMoved,
    .mouseEntered, .mouseExited, .cursorUpdate, .keyDown, .keyUp, .flagsChanged, .scrollWheel,
    .magnify, .gesture, .swipe, .rotate, .smartMagnify, .pressure,
  ]

  // MARK: Events

  func add(_ event: UserEvent) {
    pending.append(event)
    wake()
  }

  /// Makes `nextEvent` return, so it looks at `pending` again.
  private func wake() {
    let event = NSEvent.otherEvent(
      with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
      context: nil, subtype: 0, data1: 0, data2: 0)
    if let event { postEvent(event, atStart: false) }
  }

  /// `NSApplication.run` does not ask `nextEvent` in a way that can be replaced.
  override func run() {
    finishLaunching()
    let observer = CFRunLoopObserverCreateWithHandler(
      nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max
    ) { [weak self] _, _ in
      MainActor.assumeIsolated {
        if let self, self.pending.isEmpty { self.whenIdle?() }
      }
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    while true {
      autoreleasepool {
        let event = nextEvent(
          matching: .any, until: .distantFuture, inMode: .default, dequeue: true)
        if let event {
          sendEvent(event)
          updateWindows()
        }
      }
    }
  }

  /// Buttons, menus and text views call this too, while they follow the pointer.
  override func nextEvent(
    matching mask: NSEvent.EventTypeMask, until limit: Date?, inMode mode: RunLoop.Mode,
    dequeue: Bool
  ) -> NSEvent? {
    while true {
      if let event = nextUserEvent(matching: mask, dequeue: dequeue) { return event }
      let wanted = mask.union(.applicationDefined)
      guard
        let event = super.nextEvent(matching: wanted, until: limit, inMode: mode, dequeue: false)
      else { return nil }
      // The events of the person at this Mac never reach the test.
      let isWanted =
        !Self.userEvents.contains(event.type)
        && mask.contains(NSEvent.EventTypeMask(type: event.type))
      if isWanted, !dequeue { return event }
      _ = super.nextEvent(matching: wanted, until: .distantPast, inMode: mode, dequeue: true)
      if isWanted {
        current = nil
        return event
      }
    }
  }

  private func nextUserEvent(matching mask: NSEvent.EventTypeMask, dequeue: Bool) -> NSEvent? {
    while let index = pending.firstIndex(where: {
      mask.contains(NSEvent.EventTypeMask(type: $0.type))
    }) {
      let event = pending[index]
      if dequeue {
        pending.remove(at: index)
        if let pointer = event.pointer { QuietMac.pointer = pointer }
      }
      guard let made = event.make() else {
        // Its window has closed, so macOS would not deliver it either.
        if !dequeue { pending.remove(at: index) }
        continue
      }
      if dequeue { current = made }
      return made
    }
    return nil
  }

  override var currentEvent: NSEvent? { current ?? super.currentEvent }

  /// `NSApplication` gives plain keys only to the app that macOS has in front.
  override func sendEvent(_ event: NSEvent) {
    if QuietMac.isOn, [.keyDown, .keyUp].contains(event.type),
      !event.modifierFlags.contains(.command), let window = QuietMac.keyWindow
    {
      if let event = QuietMac.monitored(event) { window.sendEvent(event) }
    } else {
      super.sendEvent(event)
    }
  }

  // MARK: Focus

  override var keyWindow: NSWindow? { QuietMac.isOn ? QuietMac.keyWindow : super.keyWindow }
  override var mainWindow: NSWindow? { QuietMac.isOn ? QuietMac.mainWindow : super.mainWindow }
  override var isActive: Bool { QuietMac.isOn ? QuietMac.isActive : super.isActive }
  override var orderedWindows: [NSWindow] {
    QuietMac.isOn ? QuietMac.orderedWindows : super.orderedWindows
  }
  override var modalWindow: NSWindow? { hasOpenQuestion ? questionWindow : super.modalWindow }

  // MARK: Quitting

  /// Does what `NSApplication` does, except ending the process.
  override func terminate(_ sender: Any?) {
    guard quitting == nil else { return }
    quitting = { [weak self] mayQuit in
      guard let self else { return }
      quitting = nil
      guard mayQuit else { return }
      hasQuit = true
      delegate?.applicationWillTerminate?(
        Notification(name: NSApplication.willTerminateNotification, object: self))
    }
    switch delegate?.applicationShouldTerminate?(self) ?? .terminateNow {
    case .terminateNow: quitting?(true)
    case .terminateCancel: quitting?(false)
    case .terminateLater: break
    @unknown default: quitting?(false)
    }
  }

  override func reply(toApplicationShouldTerminate shouldTerminate: Bool) {
    quitting?(shouldTerminate)
  }
}
