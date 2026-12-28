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
  /// Whether a question or the panel for a folder is open. A real one is a modal window, and has the
  /// keyboard.
  var hasOpenQuestion = false {
    didSet {
      guard QuietMac.isOn, hasOpenQuestion != oldValue else { return }
      if hasOpenQuestion {
        windowBeforeQuestion = QuietMac.keyWindow
        QuietMac.makeKey(questionWindow)
      } else {
        QuietMac.makeKey(windowBeforeQuestion.flatMap { $0.isVisible ? $0 : nil })
      }
    }
  }
  private weak var windowBeforeQuestion: NSWindow?
  private(set) var hasQuit = false
  /// `Computing.mainThreadTime` when the last event arrived.
  private(set) var startOfEvent: TimeInterval = 0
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
      // `wake` has to get through, whatever the caller waits for.
      guard
        let event = super.nextEvent(
          matching: mask.union(.applicationDefined), until: limit, inMode: mode, dequeue: dequeue)
      else { return nil }
      if mask.contains(NSEvent.EventTypeMask(type: event.type)), belongsToTest(event) {
        if dequeue { current = nil }
        return event
      }
      if !dequeue { discard(event, inMode: mode) }
    }
  }

  /// Whether the test should see an event of macOS. Those of the person at this Mac never reach it.
  private func belongsToTest(_ event: NSEvent) -> Bool {
    !Self.userEvents.contains(event.type) && !isAboutRealFocus(event)
  }

  /// Takes an event out of the queue that was only looked at.
  private func discard(_ event: NSEvent, inMode mode: RunLoop.Mode) {
    _ = super.nextEvent(
      matching: NSEvent.EventTypeMask(type: event.type), until: .distantPast, inMode: mode,
      dequeue: true)
  }

  /// Whether macOS says that the app or its window got or lost the keyboard of this Mac. In quiet
  /// mode only the test decides that. AppKit would believe macOS, and a click on the window with the
  /// keyboard would then do nothing except bring it to the front.
  private func isAboutRealFocus(_ event: NSEvent) -> Bool {
    guard QuietMac.isOn, event.type == .appKitDefined else { return false }
    if event.subtype == .applicationActivated {
      QuietMac.disturbance = "the test took the keyboard from the app in front"
    }
    // AppKit has no names for the two about a window.
    let windowFocus: Set<Int16> = [22, 23]
    return [.applicationActivated, .applicationDeactivated].contains(event.subtype)
      || windowFocus.contains(event.subtype.rawValue)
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
      if dequeue {
        current = made
        noteButtons(made.type)
      }
      return made
    }
    return nil
  }

  private func noteButtons(_ type: NSEvent.EventType) {
    switch type {
    case .leftMouseDown: QuietMac.pressedButtons |= 1
    case .leftMouseUp: QuietMac.pressedButtons &= ~1
    case .rightMouseDown: QuietMac.pressedButtons |= 2
    case .rightMouseUp: QuietMac.pressedButtons &= ~2
    default: break
    }
  }

  override var currentEvent: NSEvent? { current ?? super.currentEvent }

  /// `NSApplication` gives plain keys only to the app that macOS has in front.
  override func sendEvent(_ event: NSEvent) {
    startOfEvent = Computing.mainThreadTime
    if QuietMac.isOn, [.keyDown, .keyUp, .flagsChanged].contains(event.type),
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
    if QuietMac.isOn { return QuietMac.orderedWindows }
    // The one of `NSApplication` leaves panels out.
    return (NSWindow.windowNumbers(options: []) ?? []).compactMap {
      window(withWindowNumber: $0.intValue)
    }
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
