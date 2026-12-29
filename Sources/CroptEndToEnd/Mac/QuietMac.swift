import AppKit

/// Keeps a test away from the person at this Mac: nothing it does can be seen, takes the keyboard
/// or listens to the real pointer.
///
/// The windows are real, but fully clear, and macOS never makes the test the active app. Which
/// window has the keyboard, which one is in front and where the pointer is are kept here instead.
/// The windows are told about it the same way as macOS does, so the app cannot tell the difference.
@MainActor
enum QuietMac {
  /// Off in real focus mode, where macOS does all of this.
  private(set) static var isOn = false
  private(set) static var isActive = false
  private(set) static weak var keyWindow: NSWindow?
  private(set) static weak var mainWindow: NSWindow?
  /// Where the pointer is, measured from the bottom left corner of the screen.
  static var pointer = CGPoint(x: 1, y: 1)
  /// How the pointer looks.
  static var cursor = NSCursor.arrow
  /// The buttons of the pointer that are down, one bit for each.
  static var pressedButtons = 0
  /// The tracking area that the event being delivered is about.
  static var areaOfEvent: NSTrackingArea?
  /// Whether macOS ever made the test the active app, or an icon was put in the real menu bar.
  static var disturbance: String?

  /// The same on every Mac, so windows get the same size and place.
  private(set) static var screenFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
  /// Without the menu bar and the Dock.
  static var visibleFrame: CGRect {
    CGRect(x: 0, y: 60, width: screenFrame.width, height: screenFrame.height - 90)
  }

  /// The windows on screen, from back to front.
  private static var windows: [NSWindow] = []
  private static var opacities: [ObjectIdentifier: CGFloat] = [:]
  private static var monitors: [(id: ObjectIdentifier, mask: UInt64, handle: Monitor)] = []
  private typealias Monitor = (NSEvent) -> NSEvent?

  static var orderedWindows: [NSWindow] { windows.reversed() }

  static func turnOn() {
    isOn = true
    replaceOrdering()
    replaceFocus()
    replacePointer()
    replaceMonitors()
    refuseMenuBarIcons()
    refuseTaps()
    showScrollBars()
  }

  /// As with a mouse, whatever this Mac has: they take room, so more can go wrong.
  private static func showScrollBars() {
    let style: @convention(block) (AnyClass) -> Int = { _ in NSScroller.Style.legacy.rawValue }
    MethodReplacement.replaceStatic("preferredScrollerStyle", of: NSScroller.self, with: style)
  }

  /// The person at this Mac may have a finger on the trackpad.
  private static func refuseTaps() {
    let tap: @convention(block) (AnyObject, Int, Int) -> Void = { _, _, _ in }
    let performer: AnyClass? = object_getClass(NSHapticFeedbackManager.defaultPerformer)
    guard let performer else { return }
    MethodReplacement.replace("performFeedbackPattern:performanceTime:", of: performer, with: tap)
  }

  /// `TestMenuBar` takes the place of the menu bar, so nothing should ask for a real icon.
  private static func refuseMenuBarIcons() {
    typealias Make = @convention(c) (NSStatusBar, Selector, CGFloat) -> NSStatusItem
    let name = "statusItemWithLength:"
    var original: Make?
    let make: @MainActor @convention(block) (NSStatusBar, CGFloat) -> NSStatusItem? = {
      bar, length in
      disturbance = "Cropt put an icon in the menu bar of this Mac"
      let item = original?(bar, NSSelectorFromString(name), length)
      item?.isVisible = false
      return item
    }
    original = MethodReplacement.replace(name, of: NSStatusBar.self, with: make)
      .function(Make.self)
  }

  /// Takes the main screen as it is.
  static func useRealScreen() {
    if let screen = NSScreen.screens.first { screenFrame = screen.frame }
  }

  /// Gives the main screen `scale` pixels per point and a fixed size, and hides the others.
  static func useScreen(scale: CGFloat, size: CGSize?) {
    if let size { screenFrame.size = size }
    let one: @convention(block) (NSObject) -> CGFloat = { _ in scale }
    MethodReplacement.replace("backingScaleFactor", of: NSWindow.self, with: one)
    MethodReplacement.replace("backingScaleFactor", of: NSScreen.self, with: one)
    let whole: @convention(block) (NSScreen) -> CGRect = { _ in screenFrame }
    MethodReplacement.replace("frame", of: NSScreen.self, with: whole)
    let visible: @convention(block) (NSScreen) -> CGRect = { _ in visibleFrame }
    MethodReplacement.replace("visibleFrame", of: NSScreen.self, with: visible)
    // No notch: SwiftUI stops the app when the notch of this Mac does not fit the frame above.
    let noInsets: @convention(block) (NSScreen) -> NSEdgeInsets = { _ in NSEdgeInsets() }
    MethodReplacement.replace("safeAreaInsets", of: NSScreen.self, with: noInsets)
    let noArea: @convention(block) (NSScreen) -> CGRect = { _ in .zero }
    for area in ["auxiliaryTopLeftArea", "auxiliaryTopRightArea"] {
      MethodReplacement.replace(area, of: NSScreen.self, with: noArea)
    }

    guard let first = NSScreen.screens.first else { return }
    let main: @convention(block) (AnyClass) -> NSScreen = { _ in first }
    MethodReplacement.replaceStatic("mainScreen", of: NSScreen.self, with: main)
    let all: @convention(block) (AnyClass) -> NSArray = { _ in [first] }
    MethodReplacement.replaceStatic("screens", of: NSScreen.self, with: all)
    let ofWindow: @convention(block) (NSWindow) -> NSScreen = { _ in first }
    MethodReplacement.replace("screen", of: NSWindow.self, with: ofWindow)
  }

  // MARK: Focus

  /// Makes `window` the one with the keyboard, as `makeKey` does.
  static func makeKey(_ window: NSWindow?) {
    guard keyWindow !== window else { return }
    let old = keyWindow
    keyWindow = window
    old?.resignKey()
    // `resignKey` may already have given the keyboard to another window.
    guard keyWindow === window else { return }
    if window == nil || window?.canBecomeMain == true { makeMain(window) }
    window?.becomeKey()
  }

  private static func makeMain(_ window: NSWindow?) {
    guard mainWindow !== window else { return }
    let old = mainWindow
    mainWindow = window
    old?.resignMain()
    window?.becomeMain()
  }

  static func activate() {
    guard !isActive else { return }
    post(NSApplication.willBecomeActiveNotification)
    isActive = true
    post(NSApplication.didBecomeActiveNotification)
  }

  /// Does what macOS does when the user clicks another app.
  static func deactivate() {
    guard isActive || keyWindow != nil else { return }
    post(NSApplication.willResignActiveNotification)
    isActive = false
    makeKey(nil)
    makeMain(nil)
    post(NSApplication.didResignActiveNotification)
  }

  private static func post(_ name: Notification.Name) {
    NotificationCenter.default.post(name: name, object: NSApplication.shared)
  }

  private static func replaceFocus() {
    // A panel that does not activate the app asks macOS for the keyboard on its own, so the person
    // at this Mac would type into the test.
    let steal: @MainActor @convention(block) (NSApplication, UInt) -> Bool = { _, _ in true }
    MethodReplacement.replace("_stealKeyFocusWithOptions:", of: NSApplication.self, with: steal)
    let makeKeyWindow: @MainActor @convention(block) (NSWindow) -> Void = { window in
      makeKey(window)
    }
    MethodReplacement.replace("makeKeyWindow", of: NSWindow.self, with: makeKeyWindow)
    let makeMainWindow: @MainActor @convention(block) (NSWindow) -> Void = { window in
      makeMain(window)
    }
    MethodReplacement.replace("makeMainWindow", of: NSWindow.self, with: makeMainWindow)
    let isKey: @MainActor @convention(block) (NSWindow) -> Bool = { window in
      keyWindow === window
    }
    MethodReplacement.replace("isKeyWindow", of: NSWindow.self, with: isKey)
    let isMain: @MainActor @convention(block) (NSWindow) -> Bool = { window in
      mainWindow === window
    }
    MethodReplacement.replace("isMainWindow", of: NSWindow.self, with: isMain)
    let activateIgnoring: @MainActor @convention(block) (NSApplication, Bool) -> Void = { _, _ in
      activate()
    }
    MethodReplacement.replace(
      "activateIgnoringOtherApps:", of: NSApplication.self, with: activateIgnoring)
    // macOS may refuse this one, and then nothing happens. See `NSApplication.takeFocus`.
    let activateIfAllowed: @convention(block) (NSApplication) -> Void = { _ in }
    MethodReplacement.replace("activate", of: NSApplication.self, with: activateIfAllowed)
  }

  // MARK: Windows

  private static func replaceOrdering() {
    let front: @MainActor @convention(block) (NSWindow) -> Void = { window in
      show(window)
    }
    MethodReplacement.replace("orderFrontRegardless", of: NSWindow.self, with: front)
    let orderFront: @MainActor @convention(block) (NSWindow, AnyObject?) -> Void = { window, _ in
      show(window)
    }
    MethodReplacement.replace("orderFront:", of: NSWindow.self, with: orderFront)
    let keyAndFront: @MainActor @convention(block) (NSWindow, AnyObject?) -> Void = { window, _ in
      show(window)
      if window.canBecomeKey { makeKey(window) }
    }
    MethodReplacement.replace("makeKeyAndOrderFront:", of: NSWindow.self, with: keyAndFront)

    // A popover would grow and fade on the real screen.
    let animates: @convention(block) (NSPopover) -> Bool = { _ in false }
    MethodReplacement.replace("animates", of: NSPopover.self, with: animates)

    // Everything else ends here, such as closing a window, a child window or a popover.
    typealias Order = @convention(c) (NSWindow, Selector, Int, Int) -> Void
    let name = "orderWindow:relativeTo:"
    var original: Order?
    let order: @MainActor @convention(block) (NSWindow, Int, Int) -> Void = {
      window, place, other in
      if place != NSWindow.OrderingMode.out.rawValue { hide(window) }
      original?(window, NSSelectorFromString(name), place, other)
      if place == NSWindow.OrderingMode.out.rawValue {
        left(window)
      } else {
        moveToFront(window)
      }
    }
    original = MethodReplacement.replace(name, of: NSWindow.self, with: order)
      .function(Order.self)

    // The app may fade a window in or let it take clicks. It reads back what it wrote, but the
    // window stays clear and out of the way of the real pointer.
    typealias SetOpacity = @convention(c) (NSWindow, Selector, CGFloat) -> Void
    var setClear: SetOpacity?
    let setOpacity: @MainActor @convention(block) (NSWindow, CGFloat) -> Void = { window, opacity in
      opacities[ObjectIdentifier(window)] = opacity
      setClear?(window, NSSelectorFromString("setAlphaValue:"), 0)
    }
    setClear = MethodReplacement.replace("setAlphaValue:", of: NSWindow.self, with: setOpacity)
      .function(SetOpacity.self)
    let opacity: @MainActor @convention(block) (NSWindow) -> CGFloat = { window in
      opacities[ObjectIdentifier(window)] ?? 1
    }
    MethodReplacement.replace("alphaValue", of: NSWindow.self, with: opacity)

    typealias SetIgnores = @convention(c) (NSWindow, Selector, Bool) -> Void
    var setIgnores: SetIgnores?
    let ignores: @convention(block) (NSWindow, Bool) -> Void = { window, _ in
      setIgnores?(window, NSSelectorFromString("setIgnoresMouseEvents:"), true)
    }
    setIgnores = MethodReplacement.replace(
      "setIgnoresMouseEvents:", of: NSWindow.self, with: ignores
    )
    .function(SetIgnores.self)
  }

  private static func hide(_ window: NSWindow) {
    window.alphaValue = window.alphaValue
    window.ignoresMouseEvents = true
    // Otherwise macOS fades a closing window out from full opacity, on the real screen.
    window.animationBehavior = .none
  }

  /// Shows `window` in front of the others of its level. For macOS it goes behind every window.
  private static func show(_ window: NSWindow) {
    hide(window)
    window.order(.below, relativeTo: 0)
    moveToFront(window)
  }

  private static func moveToFront(_ window: NSWindow) {
    windows.removeAll { $0 === window }
    let place = windows.firstIndex { $0.level.rawValue > window.level.rawValue } ?? windows.endIndex
    windows.insert(window, at: place)
  }

  /// Gives the keyboard to the next window, as macOS does when the one that has it closes.
  private static func left(_ window: NSWindow) {
    windows.removeAll { $0 === window }
    opacities[ObjectIdentifier(window)] = nil
    let wasKey = keyWindow === window
    if mainWindow === window { makeMain(nil) }
    guard wasKey else { return }
    let next = isActive ? orderedWindows.first { $0.canBecomeKey && !($0 is NSPanel) } : nil
    makeKey(next)
  }

  // MARK: The pointer

  private static func replacePointer() {
    let location: @MainActor @convention(block) (AnyClass) -> CGPoint = { _ in
      pointer
    }
    MethodReplacement.replaceStatic("mouseLocation", of: NSEvent.self, with: location)
    let buttons: @MainActor @convention(block) (AnyClass) -> Int = { _ in pressedButtons }
    MethodReplacement.replaceStatic("pressedMouseButtons", of: NSEvent.self, with: buttons)
    // Sliders skip the places that the pointer passes faster than the screen can show, and a test
    // moves the pointer at once.
    if let tracker = NSClassFromString("NSEventTracker") {
      let skipsEvents: @convention(block) (NSObject) -> Bool = { _ in false }
      MethodReplacement.replace("wantsEventCoalescing", of: tracker, with: skipsEvents)
    }
    // SwiftUI asks this one to know what the pointer is over.
    let locationInWindow: @MainActor @convention(block) (NSWindow) -> CGPoint = { window in
      window.convertPoint(fromScreen: pointer)
    }
    MethodReplacement.replace(
      "mouseLocationOutsideOfEventStream", of: NSWindow.self, with: locationInWindow)
    // AppKit knows the area of an event only when it made the event itself, and SwiftUI ignores a
    // pointer that enters an area it does not know.
    let area: @MainActor @convention(block) (NSEvent) -> NSTrackingArea? = { _ in areaOfEvent }
    MethodReplacement.replace("trackingArea", of: NSEvent.self, with: area)
    let setCursor: @MainActor @convention(block) (NSCursor) -> Void = { cursor = $0 }
    MethodReplacement.replace("set", of: NSCursor.self, with: setCursor)
    // macOS moves the window with the real pointer.
    let drag: @MainActor @convention(block) (NSWindow, NSEvent) -> Void = { window, _ in
      follow(window)
    }
    MethodReplacement.replace("performWindowDragWithEvent:", of: NSWindow.self, with: drag)
  }

  private static func follow(_ window: NSWindow) {
    let start = pointer
    let frame = window.frame
    while let event = NSApp.nextEvent(
      matching: [.leftMouseDragged, .leftMouseUp], until: .distantFuture, inMode: .eventTracking,
      dequeue: true)
    {
      window.setFrameOrigin(
        CGPoint(x: frame.minX + pointer.x - start.x, y: frame.minY + pointer.y - start.y))
      if event.type == .leftMouseUp { return }
    }
  }

  // MARK: Event monitors

  /// `NSApplication` asks the monitors when it sends an event, and `TestApplication` sends plain
  /// keys by itself.
  private static func replaceMonitors() {
    typealias Add =
      @convention(c) (
        AnyClass, Selector, UInt64, @convention(block) (NSEvent) -> NSEvent?
      ) -> AnyObject?
    let name = "addLocalMonitorForEventsMatchingMask:handler:"
    var original: Add?
    let add:
      @MainActor @convention(block) (
        AnyClass, UInt64, @escaping @convention(block) (NSEvent) -> NSEvent?
      ) -> AnyObject? = { type, mask, handle in
        let monitor = original?(type, NSSelectorFromString(name), mask, handle)
        if let monitor { monitors.append((ObjectIdentifier(monitor), mask, handle)) }
        return monitor
      }
    original = MethodReplacement.replaceStatic(name, of: NSEvent.self, with: add)
      .function(Add.self)

    typealias Remove = @convention(c) (AnyClass, Selector, AnyObject) -> Void
    var originalRemove: Remove?
    let remove: @MainActor @convention(block) (AnyClass, AnyObject) -> Void = { type, monitor in
      monitors.removeAll { $0.id == ObjectIdentifier(monitor) }
      originalRemove?(type, NSSelectorFromString("removeMonitor:"), monitor)
    }
    originalRemove = MethodReplacement.replaceStatic(
      "removeMonitor:", of: NSEvent.self, with: remove
    )
    .function(Remove.self)
  }

  /// What the monitors leave of `event`, or `nil` when one of them took it.
  static func monitored(_ event: NSEvent) -> NSEvent? {
    monitors.filter { $0.mask & NSEvent.EventTypeMask(type: event.type).rawValue != 0 }
      .reduce(Optional(event)) { event, monitor in event.flatMap(monitor.handle) }
  }
}
