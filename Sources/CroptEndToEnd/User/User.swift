import AppKit
import CroptCore

@testable import CroptApp

/// Uses Cropt as a person does: with the pointer, the keyboard and the menu, never by calling the
/// app's own code.
///
/// Every action waits until Cropt has nothing left to do. Work away from the main thread, such as
/// writing a file, can still go on. `wait(for:)` waits for its result.
@MainActor
final class User {
  let mac: TestMac
  /// What the user did, for the message of a failure.
  private(set) var steps: [String] = []
  /// How many clicks, drags, keys and choices from a menu it took. Typing a value belongs to the
  /// click on its field.
  private(set) var actionCount = 0
  /// Something that goes wrong today and has a ticket. See `knownFailure`.
  private(set) var knownFailures: [String] = []

  private let application: TestApplication
  private var delegate: AppDelegate
  private var whenIdle: [(rounds: Int, resume: CheckedContinuation<Void, Never>)] = []
  /// The time of the last event. The user takes a second for each action.
  private var time = ProcessInfo.processInfo.systemUptime
  /// How often the user pressed a button. The events of one click share it, as on a real Mac.
  private var clickNumber = 0
  /// The keys held while the pointer moves, such as ⌘.
  var modifiers: NSEvent.ModifierFlags = []
  /// The window in which the pointer went down, until it goes up.
  private var pressed: (window: NSWindow, button: MouseButton, count: Int)?
  private var hover = Hover()
  /// What went wrong while the user did something. The next wait stops the scenario.
  private var problems: [String] = []
  /// How many Captures the user knowingly loses at the end of the scenario, because they are nowhere
  /// else. Cropt has to ask about exactly these.
  var capturesToLose = 0
  /// Whether the user also knowingly loses what is on the Board.
  var losesBoard = false

  /// Pictures that are not as approved. `finish` stops the scenario for them.
  var pictureProblems: [String] = []
  /// Which references to replace instead of comparing with them.
  var approval: Approval?

  enum MouseButton {
    case left, right, middle

    fileprivate var events:
      (down: NSEvent.EventType, drag: NSEvent.EventType, up: NSEvent.EventType)
    {
      switch self {
      case .left: (.leftMouseDown, .leftMouseDragged, .leftMouseUp)
      case .right: (.rightMouseDown, .rightMouseDragged, .rightMouseUp)
      case .middle: (.otherMouseDown, .otherMouseDragged, .otherMouseUp)
      }
    }
  }

  /// How long to wait for something that should happen by itself.
  private static let patience = Duration.seconds(8)

  init(mac: TestMac, application: TestApplication) {
    self.mac = mac
    self.application = application
    delegate = AppDelegate(application: application, system: mac.systemAccess)
    application.delegate = delegate
    application.whenIdle = { [weak self] in self?.applicationIsIdle() }
  }

  // MARK: Waiting

  /// Waits until every event was handled and the main thread went to sleep.
  func settle() async {
    // More than once, because SwiftUI draws just before the thread sleeps, and that can start more.
    await withCheckedContinuation { whenIdle.append((3, $0)) }
  }

  private func applicationIsIdle() {
    guard !whenIdle.isEmpty else { return }
    let waiting = whenIdle.map { ($0.rounds - 1, $0.resume) }
    whenIdle = waiting.filter { $0.0 > 0 }
    for (rounds, resume) in waiting where rounds == 0 { resume.resume() }
    CFRunLoopWakeUp(CFRunLoopGetMain())
  }

  /// Waits until `isTrue`, and stops the scenario when that takes too long. `what` says what the
  /// user waits for.
  func wait(
    for what: String, file: String = #fileID, line: Int = #line, until isTrue: () throws -> Bool
  ) async throws {
    let limit = ContinuousClock.now + Self.patience
    while true {
      await settle()
      try checkProblems(file: file, line: line)
      if try isTrue() { return }
      guard ContinuousClock.now < limit else {
        throw Failure(
          "waited \(Self.patience) for \(what).\n\(screenReport)", file: file, line: line)
      }
      try await Task.sleep(for: .milliseconds(2))
    }
  }

  /// Stops the scenario when the user could not do what it said, or when a menu opened that it did
  /// not expect.
  func checkProblems(file: String = #fileID, line: Int = #line) throws {
    if let problem = problems.first ?? mac.menus.problem {
      throw Failure(problem, file: file, line: line)
    }
  }

  /// Waits for something that has to exist, such as a window.
  func find<Found>(
    _ what: String, file: String = #fileID, line: Int = #line, _ look: () throws -> Found?
  ) async throws -> Found {
    var found: Found?
    try await wait(for: what, file: file, line: line) {
      found = try look()
      return found != nil
    }
    guard let found else { throw Failure("no \(what)", file: file, line: line) }
    return found
  }

  /// Lets `duration` pass for Cropt, and does everything it was waiting to do, in order.
  func letTimePass(
    _ duration: Duration, file: String = #fileID, line: Int = #line
  ) async throws {
    let seconds = duration.components.seconds
    step("let \(seconds) seconds pass")
    let limit = mac.clock.now + TimeInterval(seconds)
    // What waits for the clock can start to wait again, after some work away from the main thread.
    repeat {
      try await waitUntilBackgroundRests(file: file, line: line)
    } while mac.clock.moveToNextEnd(notBeyond: limit)
    time += TimeInterval(seconds)
    try await waitUntilBackgroundRests(file: file, line: line)
  }

  // MARK: Windows

  /// Every window of Cropt on screen, from front to back.
  var windows: [NSWindow] { application.orderedWindows.filter(\.isVisible) }

  /// What there is to see and to answer, for the message of a failure.
  var screenReport: String {
    let list = windows.map { window in
      let marks = (window === application.keyWindow ? " (has the keyboard)" : "")
      let controls = window.controls.map { $0.name + ($0.isEnabled ? "" : " (disabled)") }
      return
        "  “\(window.title)” \(Swift.type(of: window))\(marks): \(controls.joined(separator: ", "))"
    }
    let question = mac.questions.current.map { "Cropt asks: “\($0.title)”\n" } ?? ""
    return question + "On screen:\n" + (list.isEmpty ? "  nothing" : list.joined(separator: "\n"))
  }

  /// Waits for the only window called `title`.
  func window(
    _ title: String, file: String = #fileID, line: Int = #line
  ) async throws -> NSWindow {
    try await find("one window called “\(title)”", file: file, line: line) {
      let found = windows.filter { $0.title == title }
      return found.count == 1 ? found.first : nil
    }
  }

  /// Waits for the only Thumbnail.
  func thumbnail(file: String = #fileID, line: Int = #line) async throws -> NSWindow {
    try await window("Thumbnail", file: file, line: line)
  }

  /// The Thumbnails, from bottom to top.
  var thumbnails: [NSWindow] {
    windows.filter { $0.title == "Thumbnail" }.sorted { $0.frame.minY < $1.frame.minY }
  }

  /// What says that a Thumbnail just left.
  func receipt(file: String = #fileID, line: Int = #line) async throws -> NSWindow {
    try await window("Receipt", file: file, line: line)
  }

  var editorWindows: [NSWindow] { windows.filter { $0 is EditorWindow } }

  // MARK: Controls

  /// Waits for the control called `name` in `window`, and for it to stand still. The actions of a
  /// Thumbnail are there only under the pointer, so it goes there first.
  func control(
    _ name: String, in window: NSWindow, file: String = #fileID, line: Int = #line
  ) async throws -> Control {
    if window.title == "Thumbnail", !window.frame.contains(QuietMac.pointer) {
      movePointer(to: CGPoint(x: window.frame.midX, y: window.frame.midY), over: window)
    }
    var last: CGRect?
    return try await find("“\(name)” in “\(window.title)”", file: file, line: line) {
      let all = window.controls.filter { $0.isCalled(name) }
      let found = all.allSatisfy(\.isText) ? all : all.filter { !$0.isText }
      guard let first = found.first else { return nil }
      // SwiftUI lists some controls twice, one inside the other.
      if let other = found.first(where: { !$0.frame.insetBy(dx: -1, dy: -1).contains(first.center) }
      ) {
        throw Failure(
          "“\(window.title)” has more than one “\(name)”: at \(first.frame) and \(other.frame)",
          file: file, line: line)
      }
      defer { last = first.frame }
      return first.frame == last ? first : nil
    }
  }

  /// Clicks the control called `name`, as VoiceOver says it. `choosing` is what to take from the
  /// menu that opens.
  func click(
    _ name: String, in window: NSWindow, choosing item: String? = nil, times: Int = 1,
    file: String = #fileID, line: Int = #line
  ) async throws {
    step("click “\(name)” in “\(window.title)”" + (item.map { " and choose “\($0)”" } ?? ""))
    let control = try await control(name, in: window, file: file, line: line)
    guard control.isEnabled else {
      throw Failure("“\(name)” is disabled", file: file, line: line)
    }
    mac.menus.choice = item
    for count in 1...times {
      press(at: control.center, in: window, count: count)
      release()
    }
    await settle()
    try checkProblems(file: file, line: line)
    if mac.menus.choice != nil {
      throw Failure("“\(name)” opened no menu", file: file, line: line)
    }
  }

  /// Clicks the control called `name` in the window of the Editor.
  func click(
    _ name: String, in editor: EditorPage, choosing item: String? = nil,
    file: String = #fileID, line: Int = #line
  ) async throws {
    try await click(name, in: editor.window, choosing: item, file: file, line: line)
  }

  /// Moves the pointer over the control called `name`.
  func hover(
    over name: String, in window: NSWindow, file: String = #fileID, line: Int = #line
  ) async throws {
    step("hover over “\(name)” in “\(window.title)”")
    let control = try await control(name, in: window, file: file, line: line)
    movePointer(to: control.center, over: window)
    await settle()
  }

  /// Drags the control called `name` out of Cropt, into another app.
  func dragOut(
    _ name: String, of window: NSWindow, file: String = #fileID, line: Int = #line
  ) async throws {
    step("drag “\(name)” out of “\(window.title)”")
    let control = try await control(name, in: window, file: file, line: line)
    let count = mac.drops.count
    await drag(
      from: control.center, to: CGPoint(x: control.center.x + 60, y: control.center.y + 60),
      in: window)
    try check(mac.drops.count, is: count + 1, "the number of drags", file: file, line: line)
  }

  // MARK: The pointer
  // Places are on the screen, measured from its bottom left corner.

  func drag(
    from start: CGPoint, to end: CGPoint, in window: NSWindow, button: MouseButton = .left
  ) async {
    press(at: start, in: window, button: button)
    move(to: end)
    release()
    await settle()
  }

  func click(
    at point: CGPoint, in window: NSWindow, button: MouseButton = .left, times: Int = 1
  ) async {
    for count in 1...times {
      press(at: point, in: window, button: button, count: count)
      release()
    }
    await settle()
  }

  /// Presses the button and holds it, until `release`.
  func press(
    at point: CGPoint, in window: NSWindow, button: MouseButton = .left, count: Int = 1
  ) {
    movePointer(to: point, over: window)
    if let top = windows.first(where: { $0.touches(point) }), top !== window {
      problems.append("“\(top.title)” \(Swift.type(of: top)) covers “\(window.title)” at \(point)")
    } else if !window.touches(point) {
      problems.append("\(point) is outside “\(window.title)”")
    }
    // A person takes a while between two clicks, but not within a double click.
    // The first is never before now, or it would seem older than a window that just appeared.
    time = count == 1 ? max(time, ProcessInfo.processInfo.systemUptime) + 1 : time + 0.1
    pressed = (window, button, count)
    if count == 1 { actionCount += 1 }
    clickNumber += 1
    guard !activate(window, at: point) else { return }
    addMouse(button.events.down, at: point)
  }

  /// Moves the pointer in a few steps, as macOS reports a drag.
  func move(to point: CGPoint) {
    guard let pressed else { return }
    let start = lastPlace
    for step in 1...8 {
      let part = CGFloat(step) / 8
      addMouse(
        pressed.button.events.drag,
        at: CGPoint(
          x: start.x + (point.x - start.x) * part, y: start.y + (point.y - start.y) * part))
    }
  }

  func release() {
    guard let pressed else { return }
    addMouse(pressed.button.events.up, at: lastPlace)
    self.pressed = nil
  }

  /// Where the last event was, also when the application did not get it yet.
  private var lastPlace = CGPoint.zero

  /// Moves the pointer to a place in `window` that is no control.
  func movePointer(to point: CGPoint, in window: NSWindow) { movePointer(to: point, over: window) }

  private func movePointer(to point: CGPoint, over window: NSWindow) {
    let last = QuietMac.pointer
    lastPlace = point
    QuietMac.pointer = point
    hover.move(
      to: point, over: window, from: last, in: windows.first { $0.touches(last) }, time: time)
  }

  /// Does what macOS does when the user clicks a window without the keyboard. Returns whether the
  /// click does nothing else, because the view under it does not take a first click.
  private func activate(_ window: NSWindow, at point: CGPoint) -> Bool {
    guard QuietMac.isOn, QuietMac.keyWindow !== window else { return false }
    let view = unsafe window.contentView?.superview?.hitTest(window.convertPoint(fromScreen: point))
    let event = NSEvent.mouseEvent(
      with: .leftMouseDown, location: window.convertPoint(fromScreen: point), modifierFlags: [],
      timestamp: time, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
      clickCount: 1, pressure: 1)
    // A popover belongs to its window, so the first click in it already counts.
    let isPopover = window.parent != nil && window.parent === QuietMac.keyWindow
    let takesClick = isPopover || view?.acceptsFirstMouse(for: event) == true
    if !window.styleMask.contains(.nonactivatingPanel) {
      QuietMac.activate()
      window.orderFront(nil)
    }
    if window.canBecomeKey, !isPopover { QuietMac.makeKey(window) }
    return !takesClick && window.canBecomeKey
  }

  private func addMouse(_ type: NSEvent.EventType, at point: CGPoint) {
    guard let pressed else { return }
    lastPlace = point
    time += 0.01
    let (window, _, count) = pressed
    let (time, modifiers, clickNumber) = (time, modifiers, clickNumber)
    application.add(
      TestApplication.UserEvent(
        type: type,
        make: { [weak window] in
          guard let window, window.isVisible else { return nil }
          let isUp = [.leftMouseUp, .rightMouseUp, .otherMouseUp].contains(type)
          return NSEvent.mouseEvent(
            with: type, location: window.convertPoint(fromScreen: point), modifierFlags: modifiers,
            timestamp: time, windowNumber: window.windowNumber, context: nil,
            eventNumber: clickNumber,
            clickCount: count, pressure: isUp ? 0 : 1)
        }, pointer: point))
  }

  // MARK: The keyboard

  /// The keys that have no letter.
  enum Key: String {
    case escape = "\u{1b}"
    case enter = "\r"
    case delete = "\u{7f}"
    case tab = "\t"
    // The arrow keys, as AppKit writes them.
    case up = "\u{F700}"
    case down = "\u{F701}"
    case left = "\u{F702}"
    case right = "\u{F703}"

    fileprivate var code: UInt16 {
      switch self {
      case .escape: 53
      case .enter: 36
      case .delete: 51
      case .tab: 48
      case .up: 126
      case .down: 125
      case .left: 123
      case .right: 124
      }
    }
  }

  func press(_ key: Key, _ modifiers: NSEvent.ModifierFlags = []) async {
    step("press \(key)")
    actionCount += 1
    addKey(key.rawValue, code: key.code, modifiers)
    await settle()
  }

  /// Presses ⌘ and a letter, and also ⇧ when the letter is a capital.
  func pressCommand(_ letter: String) async {
    let isCapital = letter != letter.lowercased()
    let modifiers: NSEvent.ModifierFlags = isCapital ? [.command, .shift] : .command
    actionCount += 1
    step("press \(modifiers.contains(.shift) ? "⇧" : "")⌘\(letter.uppercased())")
    addKey(letter, code: Self.code(of: letter), modifiers)
    await settle()
  }

  func type(_ text: String) async {
    step("type “\(text)”")
    for letter in text { addKey(String(letter), code: Self.code(of: String(letter)), []) }
    await settle()
  }

  /// Where a letter is on an American keyboard. Only shortcuts look at this.
  private static func code(of letter: String) -> UInt16 {
    let codes: [String: UInt16] = [
      "a": 0, "s": 1, "z": 6, "x": 7, "c": 8, "v": 9, "w": 13, "=": 24, "9": 25, "-": 27, "0": 29,
      "d": 2, " ": 49,
    ]
    return codes[letter.lowercased()] ?? 0
  }

  /// Presses or lets go of keys such as ⇧, and tells Cropt at once.
  func changeModifiers(to new: NSEvent.ModifierFlags) async {
    step("change the held keys")
    modifiers = new
    time += 0.1
    let time = time
    application.add(
      TestApplication.UserEvent(type: .flagsChanged) { [application] in
        guard let window = application.keyWindow else { return nil }
        return NSEvent.keyEvent(
          with: .flagsChanged, location: .zero, modifierFlags: new, timestamp: time,
          windowNumber: window.windowNumber, context: nil, characters: "",
          charactersIgnoringModifiers: "", isARepeat: false, keyCode: 56)
      })
    await settle()
  }

  /// Presses a key without letting it go, until `letGo`.
  func hold(_ letter: String) async {
    step("hold “\(letter)”")
    addKey(letter, code: Self.code(of: letter), [], types: [.keyDown])
    await settle()
  }

  func letGo(_ letter: String) async {
    addKey(letter, code: Self.code(of: letter), [], types: [.keyUp])
    await settle()
  }

  private func addKey(
    _ letter: String, code: UInt16, _ modifiers: NSEvent.ModifierFlags,
    types: [NSEvent.EventType] = [.keyDown, .keyUp]
  ) {
    time += 0.1
    for type in types {
      let time = time
      application.add(
        TestApplication.UserEvent(type: type) { [application, weak self] in
          guard let window = application.keyWindow else {
            // The key goes up after ⌘W closed the window.
            if type == .keyDown { self?.problems.append("no window of Cropt has the keyboard") }
            return nil
          }
          return NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: modifiers, timestamp: time,
            windowNumber: window.windowNumber, context: nil, characters: letter,
            charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code)
        })
    }
  }

  // MARK: Outside Cropt

  /// Chooses `title` from the menu of the icon in the menu bar.
  func chooseFromMenuBar(
    _ title: String, file: String = #fileID, line: Int = #line
  ) async throws {
    step("choose “\(title)” from the menu bar")
    actionCount += 1
    let titles = mac.menuBar.titles
    guard let menu = mac.menuBar.menu else {
      throw Failure("there is no icon in the menu bar", file: file, line: line)
    }
    if let problem = menu.choose(title) {
      throw Failure("\(problem) (\(titles.count) items)", file: file, line: line)
    }
    await settle()
  }

  /// Presses keys while any app is in front.
  func pressShortcut(
    _ keys: KeyCombination, file: String = #fileID, line: Int = #line
  ) async throws {
    step("press a global shortcut")
    actionCount += 1
    guard mac.hotKeys.press(keys) else {
      throw Failure("Cropt does not listen for these keys", file: file, line: line)
    }
    await settle()
  }

  /// Clicks another app or the wallpaper, so Cropt loses the keyboard.
  func clickAnotherApp() async {
    step("click another app")
    QuietMac.deactivate()
    await settle()
  }

  /// Opens Cropt again in Finder, while it is running.
  func openCroptAgain() async {
    step("open Cropt again")
    _ = delegate.applicationShouldHandleReopen(application, hasVisibleWindows: !windows.isEmpty)
    await settle()
  }

  // MARK: Questions

  /// Waits for Cropt to ask `title`, and answers. `yes` clicks the button that does something, and
  /// `no` the one that only closes the question.
  func answer(
    _ title: String, _ answer: Answer, file: String = #fileID, line: Int = #line
  ) async throws {
    try await wait(for: "the question “\(title)”", file: file, line: line) {
      mac.questions.current?.title == title
    }
    step("answer \(answer) to “\(title)”")
    mac.questions.answer(answer == .yes)
    await settle()
  }

  enum Answer { case yes, no }

  var hasQuit: Bool { application.hasQuit }

  /// Ends Cropt, as macOS does when the user logs out.
  func quit() { application.terminate(nil) }

  // MARK: Notes

  func step(_ text: String) {
    steps.append(text)
    ScenarioProcess.note(step: text)
  }

  /// Checks something that goes wrong today. `ticket` will repair it. `today` is a part of what the
  /// check says now, so another mistake in the same place is not taken for this one.
  ///
  /// The run goes on and names it. Once the check passes, the run fails, so nobody forgets to turn
  /// it into an ordinary check. Put only the check itself inside: anything before it still has to
  /// work.
  func knownFailure(
    _ what: String, ticket: Int, today: String, file: String = #fileID, line: Int = #line,
    _ body: () throws -> Void
  ) throws {
    do {
      try body()
    } catch let failure as Failure where failure.message.contains(today) {
      knownFailures.append("\(what) (ticket \(ticket))")
      return
    }
    throw Failure(
      "“\(what)” works now. Remove `knownFailure` around it and keep the check.", file: file,
      line: line)
  }
}

extension NSWindow {
  /// Whether `point` of the screen is in the window or on its edge.
  fileprivate func touches(_ point: CGPoint) -> Bool {
    frame.insetBy(dx: -1, dy: -1).contains(point)
  }
}
