import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Global shortcuts")
struct ShortcutTests {
  /// What macOS keeps while Cropt is closed.
  private let settings = InMemorySettings()

  /// Opens Cropt, as the user does after quitting it.
  private func openCropt(refusing refused: Set<KeyCombination> = []) async -> InMemoryCropt {
    let cropt = InMemoryCropt(settings: settings)
    cropt.shortcuts.refused = refused
    await cropt.controller.start()
    return cropt
  }

  /// Records `keys` for `start`, as the user does in the Shortcuts tab.
  private func record(_ keys: KeyCombination, for start: CaptureStart, in cropt: InMemoryCropt) {
    cropt.controller.shortcuts.startRecording(start)
    cropt.controller.shortcuts.record(keys)
  }

  @Test("Option+Shift with 4, 5 and 6 start the Capture Modes until the user changes them")
  func defaults() async {
    let cropt = await openCropt()

    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
    #expect(cropt.shortcuts.command(for: .optionShift5) == .captureWindow)
    #expect(cropt.shortcuts.command(for: .optionShift6) == .captureScrolling)
  }

  @Test("A new shortcut works at once and after Cropt opens again")
  func change() async {
    let cropt = await openCropt()
    record(.controlOption7, for: .area, in: cropt)

    for cropt in [cropt, await openCropt()] {
      #expect(cropt.shortcuts.command(for: .controlOption7) == .captureArea)
      #expect(cropt.shortcuts.command(for: .optionShift4) == nil)
      #expect(cropt.shortcuts.command(for: .optionShift5) == .captureWindow)
    }
  }

  @Test("A removed shortcut does nothing, also after Cropt opens again")
  func remove() async throws {
    let cropt = await openCropt()
    cropt.controller.shortcuts.remove(.window)

    for cropt in [cropt, await openCropt()] {
      #expect(cropt.shortcuts.command(for: .optionShift5) == nil)
      #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
      let item = try #require(
        cropt.controller.menuGroups.joined().first { $0.title == "Capture Window" })
      #expect(item.shortcut == nil)
      #expect(cropt.user.messages.isEmpty)
    }
  }

  @Test("Restoring the defaults brings back all three")
  func restoreDefaults() async {
    let cropt = await openCropt()
    record(.controlOption7, for: .area, in: cropt)
    cropt.controller.shortcuts.remove(.window)
    record(.optionShift4, for: .scrolling, in: cropt)

    cropt.controller.shortcuts.restoreDefaults()

    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
    #expect(cropt.shortcuts.command(for: .optionShift5) == .captureWindow)
    #expect(cropt.shortcuts.command(for: .optionShift6) == .captureScrolling)
    #expect(cropt.shortcuts.command(for: .controlOption7) == nil)
  }

  // MARK: The Self-Timer

  @Test("The Self-Timer has no shortcuts until the user adds them, and they last after a restart")
  func selfTimer() async throws {
    let cropt = await openCropt()
    let shortcuts = cropt.controller.shortcuts
    #expect(shortcuts.name(for: .areaWithSelfTimer) == nil)
    #expect(shortcuts.name(for: .windowWithSelfTimer) == nil)

    record(.controlOption7, for: .areaWithSelfTimer, in: cropt)
    record(.controlOption8, for: .windowWithSelfTimer, in: cropt)

    for cropt in [cropt, await openCropt()] {
      #expect(cropt.shortcuts.command(for: .controlOption7) == .captureAreaWithSelfTimer)
      #expect(cropt.shortcuts.command(for: .controlOption8) == .captureWindowWithSelfTimer)
      #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
      let item = try #require(
        cropt.controller.menuGroups.joined().first { $0.title == "Capture Area with Self-Timer" })
      #expect(item.shortcut?.key == "7")
    }

    shortcuts.restoreDefaults()
    #expect(cropt.shortcuts.command(for: .controlOption7) == nil)
  }

  @Test("A shortcut for the Self-Timer cannot take the keys of a Capture Mode")
  func selfTimerDuplicate() async throws {
    let cropt = await openCropt()

    record(.optionShift5, for: .areaWithSelfTimer, in: cropt)

    let note = try #require(cropt.controller.shortcuts.note(for: .areaWithSelfTimer))
    #expect(note.contains("Capture Window"))
  }

  // MARK: Recording

  @Test("No shortcut works while the user records one, and Escape brings them back unchanged")
  func silentWhileRecording() async {
    let cropt = await openCropt()

    cropt.controller.shortcuts.startRecording(.area)
    for keys in [KeyCombination.optionShift4, .optionShift5, .optionShift6] {
      #expect(cropt.shortcuts.command(for: keys) == nil)
    }

    cropt.controller.shortcuts.record(KeyCombination(keyCode: 53, modifiers: []))  // Escape
    #expect(cropt.controller.shortcuts.recording == nil)
    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
    #expect(cropt.shortcuts.command(for: .optionShift5) == .captureWindow)
  }

  @Test("Leaving the window while recording brings the shortcuts back")
  func stopRecording() async {
    let cropt = await openCropt()

    cropt.controller.shortcuts.startRecording(.area)
    cropt.controller.shortcuts.stopRecording()

    #expect(cropt.controller.shortcuts.recording == nil)
    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
  }

  @Test("Keys pressed when nothing is being recorded change nothing")
  func notRecording() async {
    let cropt = await openCropt()

    cropt.controller.shortcuts.record(.controlOption7)

    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
    #expect(cropt.shortcuts.command(for: .controlOption7) == nil)
  }

  // MARK: Refused keys

  @Test(
    "Keys that belong to typing, to the app in front or to macOS are refused, with the reason",
    arguments: [
      (KeyCombination(keyCode: 0, modifiers: []), "Hold ⌘, ⌥ or ⌃ too"),
      (KeyCombination(keyCode: 0, modifiers: [.shift]), "Hold ⌘, ⌥ or ⌃ too"),
      (KeyCombination(keyCode: 8, modifiers: [.command]), "⌘C is for the menus"),
      (KeyCombination(keyCode: 6, modifiers: [.command, .shift]), "⇧⌘Z is for the menus"),
      (KeyCombination(keyCode: 12, modifiers: [.command, .control]), "macOS uses ⌃⌘Q"),
      (KeyCombination(keyCode: 53, modifiers: [.command, .option]), "macOS uses ⌥⌘Esc"),
      (KeyCombination(keyCode: 49, modifiers: [.control, .option]), "macOS uses ⌃⌥Space"),
    ])
  func refusedKeys(_ keys: KeyCombination, reason: String) async throws {
    let cropt = await openCropt()
    cropt.keyboard.systemShortcuts = [KeyCombination(keyCode: 49, modifiers: [.control, .option])]

    record(keys, for: .area, in: cropt)

    #expect(try #require(cropt.controller.shortcuts.note(for: .area)).hasPrefix(reason))
    #expect(cropt.controller.shortcuts.note(for: .window) == nil)
    // Cropt still waits, so the user can try other keys at once.
    #expect(cropt.controller.shortcuts.recording == .area)
    #expect(cropt.shortcuts.command(for: keys) == nil)

    cropt.controller.shortcuts.record(.controlOption7)
    #expect(cropt.controller.shortcuts.note(for: .area) == nil)
    #expect(cropt.shortcuts.command(for: .controlOption7) == .captureArea)
  }

  @Test("Two Capture Modes cannot have the same shortcut")
  func duplicate() async throws {
    let cropt = await openCropt()

    record(.optionShift5, for: .area, in: cropt)

    let note = try #require(cropt.controller.shortcuts.note(for: .area))
    #expect(note.contains("Capture Window"))
    cropt.controller.shortcuts.stopRecording()
    #expect(cropt.controller.shortcuts.note(for: .area) == nil)
    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
    #expect(cropt.shortcuts.command(for: .optionShift5) == .captureWindow)
  }

  @Test("The user can record the keys a Capture Mode already has")
  func sameKeys() async {
    let cropt = await openCropt()

    record(.optionShift4, for: .area, in: cropt)

    #expect(cropt.controller.shortcuts.note(for: .area) == nil)
    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
  }

  // MARK: What the user reads

  @Test(
    "Keys are written as macOS writes them",
    arguments: [
      (KeyCombination(keyCode: 0, modifiers: [.command, .shift, .option, .control]), "⌃⌥⇧⌘A"),
      (KeyCombination(keyCode: 96, modifiers: [.option]), "⌥F5"),
      (KeyCombination(keyCode: 126, modifiers: [.control, .shift]), "⌃⇧↑"),
      (KeyCombination(keyCode: 84, modifiers: [.option]), "⌥Keypad 2"),
      (KeyCombination(keyCode: 200, modifiers: [.option]), "⌥Key 200"),
    ])
  func names(_ keys: KeyCombination, name: String) async {
    let cropt = await openCropt()

    record(keys, for: .area, in: cropt)

    #expect(cropt.controller.shortcuts.name(for: .area) == name)
  }

  @Test("The window and the menu show what the key types in the user's keyboard layout")
  func otherLayout() async throws {
    let cropt = await openCropt()
    cropt.keyboard.characters[21] = "'"  // The key for 4 on a French keyboard.

    #expect(cropt.controller.shortcuts.name(for: .area) == "⌥⇧'")
    let item = try #require(
      cropt.controller.menuGroups.joined().first { $0.command == .captureArea })
    #expect(item.shortcut?.key == "'")
    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
  }

  // MARK: When macOS refuses

  @Test("Shortcuts macOS refuses at the start are told once, in one message")
  func refusedAtStart() async throws {
    let cropt = await openCropt(refusing: [.optionShift4, .optionShift6])

    #expect(cropt.user.messages.count == 1)
    let message = try #require(cropt.user.messages.first)
    #expect(message.text.contains("Capture Area (⌥⇧4)"))
    #expect(message.text.contains("Capture Scrolling Content (⌥⇧6)"))
    #expect(!message.text.contains("Capture Window"))
    #expect(cropt.controller.shortcuts.note(for: .area) != nil)
    #expect(cropt.controller.shortcuts.note(for: .window) == nil)
    // The others still work.
    #expect(cropt.shortcuts.command(for: .optionShift5) == .captureWindow)

    let next = await openCropt(refusing: [.optionShift4, .optionShift6])
    #expect(next.user.messages.isEmpty)
    #expect(next.controller.shortcuts.note(for: .area) != nil)
  }

  @Test("A refusal is told again when the shortcut worked in between")
  func refusedAgain() async {
    _ = await openCropt(refusing: [.optionShift4])
    _ = await openCropt()

    #expect(await openCropt(refusing: [.optionShift4]).user.messages.count == 1)
  }

  @Test("The message about a refused shortcut can open the settings")
  func openSettingsFromMessage() async {
    let cropt = InMemoryCropt(settings: settings)
    cropt.shortcuts.refused = [.optionShift4]
    cropt.user.acceptsMessages = true

    await cropt.controller.start()

    #expect(cropt.settingsWindow.isOpen)
  }

  @Test("New keys that macOS refuses are explained, and the old shortcut keeps working")
  func refusedWhileRecording() async throws {
    let cropt = await openCropt(refusing: [.controlOption7])

    record(.controlOption7, for: .area, in: cropt)

    let note = try #require(cropt.controller.shortcuts.note(for: .area))
    #expect(note.contains("⌃⌥7"))
    #expect(cropt.controller.shortcuts.recording == .area)
    #expect(cropt.shortcuts.command(for: .optionShift5) == nil)

    cropt.controller.shortcuts.stopRecording()
    #expect(cropt.shortcuts.command(for: .optionShift4) == .captureArea)
    #expect(cropt.user.messages.isEmpty)
    #expect(await openCropt().shortcuts.command(for: .optionShift4) == .captureArea)
  }

  @Test("A refusal the user already saw in the settings is not told again at the start")
  func refusedInSettings() async {
    let cropt = await openCropt()
    cropt.controller.shortcuts.remove(.area)
    cropt.shortcuts.refused = [.optionShift4]

    cropt.controller.shortcuts.restoreDefaults()

    #expect(cropt.controller.shortcuts.note(for: .area) != nil)
    #expect(await openCropt(refusing: [.optionShift4]).user.messages.isEmpty)
  }

  @Test("A refusal that appears when the user leaves the window is told at the next start")
  func refusedAfterLeaving() async {
    let cropt = await openCropt()
    cropt.controller.shortcuts.startRecording(.window)
    cropt.shortcuts.refused = [.optionShift4]

    cropt.controller.shortcuts.stopRecording()

    #expect(await openCropt(refusing: [.optionShift4]).user.messages.count == 1)
  }

  @Test("When a damaged setting gives two Capture Modes the same keys, only the first has them")
  func duplicateFromDamagedSetting() async throws {
    let cropt = await openCropt()
    record(.controlOption7, for: .area, in: cropt)
    record(.optionShift4, for: .scrolling, in: cropt)
    settings.set(Data("damaged".utf8), for: "captureAreaShortcut")

    let next = await openCropt()

    #expect(next.shortcuts.command(for: .optionShift4) == .captureArea)
    #expect(next.controller.shortcuts.note(for: .area) == nil)
    let note = try #require(next.controller.shortcuts.note(for: .scrolling))
    #expect(note.contains("Capture Area already uses ⌥⇧4"))
    #expect(next.user.messages.count == 1)
  }

  @Test("Escape alone can never be a shortcut, even when a damaged setting says so")
  func escapeFromDamagedSetting() async throws {
    let escape = KeyCombination(keyCode: 53, modifiers: [])
    settings.set(try JSONEncoder().encode(escape), for: "captureAreaShortcut")

    let cropt = await openCropt()

    #expect(cropt.shortcuts.command(for: escape) == nil)
    #expect(cropt.controller.shortcuts.name(for: .area) == nil)
    #expect(cropt.shortcuts.command(for: .optionShift5) == .captureWindow)
  }

  @Test("Recording keys during a Self-Timer changes neither the wait nor the new shortcut")
  func recordDuringSelfTimer() async throws {
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    let cropt = InMemoryCropt(screen: screen, settings: settings)
    await cropt.controller.start()
    cropt.user.selection = AreaSelection(
      display: Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1),
      rect: CGRect(x: 0, y: 0, width: 10, height: 10))
    cropt.clock.whileWaiting = { record(.controlOption7, for: .window, in: cropt) }

    await cropt.controller.perform(.captureAreaWithSelfTimer)

    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(cropt.shortcuts.command(for: .controlOption7) == .captureWindow)
  }
}
