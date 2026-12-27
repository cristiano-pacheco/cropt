import CroptCore
import Testing

@MainActor
@Suite("Menu bar menu")
struct AppMenuTests {
  @Test("The user can quit Cropt from the menu")
  func quitFromMenu() throws {
    let application = InMemoryApplication()
    let controller = AppController(application: application)

    let quit = try #require(controller.menuItems.first { $0.title == "Quit Cropt" })
    #expect(application.isRunning)

    controller.perform(quit.command)

    #expect(!application.isRunning)
  }
}
