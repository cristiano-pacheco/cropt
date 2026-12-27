import Observation

/// The global shortcuts that start a Capture: what they are, and how the user changes them.
@MainActor
@Observable
public final class CaptureShortcuts {
  /// What the keys Cropt waits for will start, or `nil`.
  public private(set) var recording: CaptureStart?

  /// The last keys the user pressed while recording, when Cropt did not accept them.
  private var refused: (keys: KeyCombination, reason: ShortcutRefusal)?
  /// What has a shortcut that macOS refused, so pressing it does nothing.
  private var notWorking: Set<CaptureStart> = []

  private let settings: AppSettings
  private let registrar: any GlobalShortcutRegistering
  private let keyboard: any KeyboardReading

  init(
    settings: AppSettings, registrar: any GlobalShortcutRegistering, keyboard: any KeyboardReading
  ) {
    self.settings = settings
    self.registrar = registrar
    self.keyboard = keyboard
  }

  /// Makes the shortcuts work. Returns a message when macOS refused some that the user does not
  /// know about yet.
  func start() -> AppMessage? {
    let known = settings[.knownRefusedShortcuts]
    register()
    let newlyRefused = CaptureStart.allCases.filter { start in
      guard notWorking.contains(start), let keys = currentKeys(for: start) else {
        return false
      }
      return !known.contains(keys)
    }
    guard !newlyRefused.isEmpty else { return nil }
    markRefusalsAsKnown()
    return .shortcutsNotWorking(
      newlyRefused.map { start in "\(start.title) (\(name(for: start) ?? ""))" },
      menuBarIconIsShown: settings[.showsMenuBarIcon])
  }

  /// Waits for the new keys of `start`. Until then no shortcut works, so the user can press the
  /// keys of another one.
  public func startRecording(_ start: CaptureStart) {
    recording = start
    refused = nil
    silenceShortcuts()
  }

  /// Stops waiting and keeps the shortcuts as they are.
  public func stopRecording() {
    guard recording != nil else { return }
    finishRecording()
  }

  /// Takes the keys the user pressed as the new shortcut of what is being recorded.
  ///
  /// Escape alone stops recording. When the keys cannot be used, `note(for:)` says why and Cropt
  /// waits for others.
  public func record(_ keys: KeyCombination) {
    guard let start = recording else { return }
    guard keys != .escape else { return stopRecording() }
    if let reason = refusal(of: keys, for: start) {
      refused = (keys, reason)
      return
    }
    guard canRegister(keys, for: start) else {
      refused = (keys, .notRegistered)
      return
    }
    settings[.shortcut(for: start)] = keys
    finishRecording()
    markRefusalsAsKnown()
  }

  /// Leaves `start` without a shortcut. The menu still starts it.
  public func remove(_ start: CaptureStart) {
    settings[.shortcut(for: start)] = nil
    finishRecording()
    markRefusalsAsKnown()
  }

  /// Puts every shortcut back to what it was before the user changed anything.
  public func restoreDefaults() {
    for start in CaptureStart.allCases { settings.reset(.shortcut(for: start)) }
    finishRecording()
    markRefusalsAsKnown()
  }

  // MARK: What the user reads

  /// The keys that start `start` in the user's keyboard layout, such as `⌥⇧4`, or `nil` when it has
  /// no shortcut.
  public func name(for start: CaptureStart) -> String? {
    currentKeys(for: start).map(name)
  }

  /// What the user should know about the shortcut of `start`, or `nil`.
  public func note(for start: CaptureStart) -> String? {
    if start == recording, let refused {
      return refused.reason.text(keys: name(of: refused.keys))
    }
    guard notWorking.contains(start), let keys = currentKeys(for: start) else { return nil }
    if let other = self.other(with: keys, than: start) {
      return ShortcutRefusal.usedBy(other).text(keys: name(of: keys))
    }
    return "This shortcut does not work: macOS did not accept it. Choose other keys or remove it."
  }

  /// The shortcut as a menu shows it, or `nil` when the user removed it.
  func menuShortcut(for start: CaptureStart) -> Shortcut? {
    guard let keys = currentKeys(for: start),
      let character = SpecialKey.byKeyCode[keys.keyCode]?.character
        ?? keyboard.character(for: keys.keyCode)
    else { return nil }
    return Shortcut(key: character, modifiers: keys.modifiers)
  }

  private func name(of keys: KeyCombination) -> String {
    // The order macOS uses in menus.
    let symbols: [(Shortcut.Modifier, String)] = [
      (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
    ]
    let held = symbols.filter { keys.modifiers.contains($0.0) }.map(\.1).joined()
    let key =
      SpecialKey.byKeyCode[keys.keyCode]?.name
      ?? keyboard.character(for: keys.keyCode)?.uppercased() ?? "Key \(keys.keyCode)"
    return held + key
  }

  // MARK: Rules

  /// The shortcut of `start`, or `nil` when it has none. A damaged setting cannot claim a
  /// key alone, such as Escape, because no other app would get that key.
  private func currentKeys(for start: CaptureStart) -> KeyCombination? {
    guard let keys = settings[.shortcut(for: start)], keys.leavesTypingAlone else { return nil }
    return keys
  }

  private func refusal(of keys: KeyCombination, for start: CaptureStart) -> ShortcutRefusal? {
    guard keys.leavesTypingAlone else { return .needsModifier }
    if keyboard.systemShortcuts.contains(keys) || isAlwaysUsedByMacOS(keys) { return .usedByMacOS }
    // ⌘ with one key is how every app writes its own shortcuts, such as ⌘C.
    if keys.modifiers == [.command] || isRedo(keys) { return .usedByApps }
    return other(with: keys, than: start).map { .usedBy($0) }
  }

  private func other(with keys: KeyCombination, than start: CaptureStart) -> CaptureStart? {
    CaptureStart.allCases.first { $0 != start && currentKeys(for: $0) == keys }
  }

  /// Whether `keys` lock the screen, log out, force apps to quit or switch apps. macOS does not
  /// list these among its shortcuts.
  private func isAlwaysUsedByMacOS(_ keys: KeyCombination) -> Bool {
    switch keys.keyCode {
    case SpecialKey.escapeCode:
      return keys.modifiers.isSuperset(of: [.command, .option])
    case SpecialKey.tabCode:
      return keys.modifiers == [.command] || keys.modifiers == [.command, .shift]
    default:
      let locksOrLogsOut: Set<Set<Shortcut.Modifier>> = [
        [.command, .control], [.command, .shift], [.command, .option, .shift],
      ]
      return keyboard.character(for: keys.keyCode) == "q" && locksOrLogsOut.contains(keys.modifiers)
    }
  }

  private func isRedo(_ keys: KeyCombination) -> Bool {
    keys.modifiers == [.command, .shift] && keyboard.character(for: keys.keyCode) == "z"
  }

  // MARK: Registering

  private func finishRecording() {
    recording = nil
    refused = nil
    register()
  }

  private func silenceShortcuts() {
    _ = registrar.register([])
  }

  /// Tries `keys` alone and lets go of them again, because the user is still recording.
  private func canRegister(_ keys: KeyCombination, for start: CaptureStart) -> Bool {
    defer { silenceShortcuts() }
    return registrar.register([GlobalShortcut(keys: keys, command: start.command)]).isEmpty
  }

  private func register() {
    let shortcuts = CaptureStart.allCases.compactMap { start in
      currentKeys(for: start).map { GlobalShortcut(keys: $0, command: start.command) }
    }
    // The settings window never allows it, but a damaged setting can bring back a default that
    // another shortcut has.
    let duplicates = shortcuts.enumerated().filter { index, shortcut in
      shortcuts[..<index].contains { $0.keys == shortcut.keys }
    }.map(\.element)
    let refused = registrar.register(shortcuts.filter { !duplicates.contains($0) })
    notWorking = Set(
      CaptureStart.allCases.filter { start in
        (refused + duplicates).contains { $0.command == start.command }
      })
    // A shortcut that works again is news if it stops working later.
    settings[.knownRefusedShortcuts].removeAll { !keysNotWorking.contains($0) }
  }

  private var keysNotWorking: [KeyCombination] {
    CaptureStart.allCases.filter(notWorking.contains).compactMap { currentKeys(for: $0) }
  }

  /// Remembers that the user knows which shortcuts do not work, so the next start is quiet.
  private func markRefusalsAsKnown() {
    settings[.knownRefusedShortcuts] = keysNotWorking
  }
}
