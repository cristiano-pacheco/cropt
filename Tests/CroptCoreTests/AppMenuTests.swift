import CroptCore
import Testing

@MainActor
@Suite("Menu bar menu")
struct AppMenuTests {
  @Test("The user can quit Cropt from the menu")
  func quitFromMenu() async throws {
    let cropt = InMemoryCropt()

    let quit = try #require(cropt.controller.menuItems.first { $0.title == "Quit Cropt" })
    #expect(cropt.application.isRunning)

    await cropt.controller.perform(quit.command)

    #expect(!cropt.application.isRunning)
  }
}
