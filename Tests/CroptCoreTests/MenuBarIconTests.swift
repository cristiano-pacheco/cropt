import CroptCore
import Testing

@MainActor
@Suite("The menu bar icon")
struct MenuBarIconTests {
  private let store = InMemorySettings()

  /// Restarts Cropt with the settings it had, as when the user opens it again after quitting.
  private func open(atLogin: Bool = false) async -> InMemoryCropt {
    let cropt = InMemoryCropt(settings: store)
    await cropt.controller.start(atLogin: atLogin)
    return cropt
  }

  private func hideIcon() async -> InMemoryCropt {
    let cropt = await open()
    cropt.user.acceptsMessages = true
    await cropt.controller.changeMenuBarIcon(isShown: false)
    return cropt
  }

  @Test("The icon is there from the start, and no window opens")
  func shownByDefault() async {
    let cropt = await open()

    #expect(cropt.menuBar.showsIcon)
    #expect(!cropt.settingsWindow.isOpen)
  }

  @Test("Hiding the icon says how to get back, and then hides it, also after a restart")
  func hide() async throws {
    let cropt = await hideIcon()

    #expect(!cropt.menuBar.showsIcon)
    #expect(!cropt.controller.showsMenuBarIcon)
    let message = try #require(cropt.user.messages.first)
    #expect(message.text.contains("open Cropt again"))
    #expect(message.text.contains("Self-Timer"), "Its commands are only in the menu at first")
    #expect(await !open().menuBar.showsIcon)
  }

  @Test("The user can keep the icon after reading what hiding it means")
  func keep() async {
    let cropt = await open()

    await cropt.controller.changeMenuBarIcon(isShown: false)

    #expect(cropt.menuBar.showsIcon)
    #expect(cropt.controller.showsMenuBarIcon)
  }

  @Test("Once the icon was hidden, hiding it again does not explain it again")
  func warnOnce() async {
    _ = await hideIcon()
    let cropt = await open()

    await cropt.controller.changeMenuBarIcon(isShown: true)
    #expect(cropt.menuBar.showsIcon)
    await cropt.controller.changeMenuBarIcon(isShown: false)

    #expect(!cropt.menuBar.showsIcon)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("With the icon hidden, opening Cropt again while it runs shows the settings")
  func openAgain() async {
    let cropt = await hideIcon()

    await cropt.controller.perform(.openSettings)  // What the app does when it is opened again.

    #expect(cropt.settingsWindow.isOpen)
  }

  @Test("With the icon hidden, opening Cropt after quitting shows the settings")
  func openAfterQuitting() async {
    _ = await hideIcon()

    #expect(await open().settingsWindow.isOpen)
  }

  @Test("With the icon hidden, a start at login stays out of the way")
  func startAtLogin() async {
    _ = await hideIcon()

    #expect(await !open(atLogin: true).settingsWindow.isOpen)
  }

  @Test("A message about shortcuts mentions the icon only when it is there")
  func refusedShortcuts() async throws {
    func message(from cropt: InMemoryCropt) async throws -> String {
      cropt.shortcuts.refused = [.optionShift4]
      await cropt.controller.start()
      return try #require(cropt.user.messages.first).text
    }
    #expect(try await message(from: InMemoryCropt()).contains("icon"))

    _ = await hideIcon()
    let store = store
    #expect(try await !message(from: InMemoryCropt(settings: store)).contains("icon"))
  }
}
