import CroptCore
import Testing

@MainActor
@Suite("Menu bar menu")
struct AppMenuTests {
  @Test("The user can quit Cropt from the menu")
  func quitFromMenu() async throws {
    let user = ScriptedUser()
    let application = InMemoryApplication()
    let controller = AppController(
      application: application, screen: InMemoryScreen(), areaSelector: user,
      clipboard: InMemoryClipboard(), messages: user)

    let quit = try #require(controller.menuItems.first { $0.title == "Quit Cropt" })
    #expect(application.isRunning)

    await controller.perform(quit.command)

    #expect(!application.isRunning)
  }
}
