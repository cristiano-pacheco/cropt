import Observation

/// The global shortcut of each Capture Mode: what it is, and how the user changes it.
@MainActor
@Observable
public final class CaptureShortcuts {
  /// The Capture Mode whose new keys Cropt waits for, or `nil`.
  public private(set) var recordingMode: CaptureMode?

  /// The last keys the user pressed while recording, when Cropt did not accept them.
  private var refused: (keys: KeyCombination, reason: ShortcutRefusal)?
  /// The Capture Modes whose shortcut macOS refused, so pressing it does nothing.
  private var notWorking: Set<CaptureMode> = []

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
    let news = CaptureMode.allCases.filter { mode in
      guard notWorking.contains(mode), let keys = settings[.shortcut(for: mode)] else {
        return false
      }
      return !known.contains(keys)
    }
    guard !news.isEmpty else { return nil }
    return .shortcutsNotWorking(
      news.map { mode in "\(mode.title) (\(name(for: mode) ?? ""))" })
  }

  /// Waits for the new keys of `mode`. Until then no shortcut works, so the user can press the keys
  /// of another one.
  public func startRecording(_ mode: CaptureMode) {
    recordingMode = mode
    refused = nil
    _ = registrar.register([])
  }

  /// Stops waiting and keeps the shortcuts as they are.
  public func stopRecording() {
    guard recordingMode != nil else { return }
    finishRecording()
  }

  /// Takes the keys the user pressed as the new shortcut of the Capture Mode being recorded.
  ///
  /// Escape alone stops recording. When the keys cannot be used, `note(for:)` says why and Cropt
  /// waits for others.
  public func record(_ keys: KeyCombination) {
    guard let mode = recordingMode else { return }
    guard keys != .escape else { return stopRecording() }
    if let reason = refusal(of: keys, for: mode) {
      refused = (keys, reason)
      return
    }
    guard canRegister(keys, for: mode) else {
      refused = (keys, .notRegistered)
      return
    }
    settings[.shortcut(for: mode)] = keys
    finishRecording()
  }

  /// Leaves `mode` without a shortcut. The menu still starts it.
  public func remove(_ mode: CaptureMode) {
    settings[.shortcut(for: mode)] = nil
    finishRecording()
  }

  /// Gives every Capture Mode the shortcut it had before the user changed anything.
  public func restoreDefaults() {
    for mode in CaptureMode.allCases { settings.reset(.shortcut(for: mode)) }
    finishRecording()
  }

  // MARK: What the user reads

  /// The keys of a Capture Mode in the user's keyboard layout, such as `⌥⇧4`, or `nil` when it has
  /// no shortcut.
  public func name(for mode: CaptureMode) -> String? {
    settings[.shortcut(for: mode)].map(name)
  }

  /// What the user should know about the shortcut of a Capture Mode, or `nil`.
  public func note(for mode: CaptureMode) -> String? {
    if mode == recordingMode, let refused {
      return refused.reason.text(keys: name(of: refused.keys))
    }
    guard notWorking.contains(mode) else { return nil }
    return "This shortcut does not work: macOS did not accept it. Choose other keys or remove it."
  }

  /// The shortcut as a menu shows it, or `nil` when the user removed it.
  func menuShortcut(for mode: CaptureMode) -> Shortcut? {
    guard let keys = settings[.shortcut(for: mode)],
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

  private func refusal(of keys: KeyCombination, for mode: CaptureMode) -> ShortcutRefusal? {
    guard !keys.modifiers.isDisjoint(with: [.command, .option, .control]) else {
      return .needsModifier
    }
    if keyboard.systemShortcuts.contains(keys) || isAlwaysUsedByMacOS(keys) { return .usedByMacOS }
    // ⌘ with one key is how every app writes its own shortcuts, such as ⌘C.
    if keys.modifiers == [.command] || isRedo(keys) { return .usedByApps }
    let other = CaptureMode.allCases.first { $0 != mode && settings[.shortcut(for: $0)] == keys }
    return other.map { .usedBy($0) }
  }

  /// Whether `keys` lock the screen, log out, force apps to quit or switch apps. macOS does not
  /// list these among its shortcuts.
  private func isAlwaysUsedByMacOS(_ keys: KeyCombination) -> Bool {
    switch keys.keyCode {
    case KeyCombination.escape.keyCode:
      return keys.modifiers.isSuperset(of: [.command, .option])
    case KeyCombination.tabKeyCode:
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
    recordingMode = nil
    refused = nil
    register()
  }

  /// Tries `keys` alone and lets go of them again, because the user is still recording.
  private func canRegister(_ keys: KeyCombination, for mode: CaptureMode) -> Bool {
    defer { _ = registrar.register([]) }
    return registrar.register([GlobalShortcut(keys: keys, command: mode.command)]).isEmpty
  }

  private func register() {
    let shortcuts = CaptureMode.allCases.compactMap { mode in
      settings[.shortcut(for: mode)].map { GlobalShortcut(keys: $0, command: mode.command) }
    }
    let refused = registrar.register(shortcuts)
    notWorking = Set(
      CaptureMode.allCases.filter { mode in refused.contains { $0.command == mode.command } })
    // The start tells the user, and so does the window for any later change.
    settings[.knownRefusedShortcuts] = refused.map(\.keys)
  }
}

extension KeyCombination {
  fileprivate static let escape = Self(keyCode: 53, modifiers: [])
  fileprivate static let tabKeyCode: UInt16 = 48
}
