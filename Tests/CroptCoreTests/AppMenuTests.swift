import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("Menu bar menu")
struct AppMenuTests {
  @Test("The user can quit Cropt from the menu")
  func quitFromMenu() async throws {
    let cropt = InMemoryCropt()

    let quit = try #require(cropt.controller.menuGroups.joined().first { $0.title == "Quit Cropt" })
    #expect(cropt.application.isRunning)

    await cropt.controller.perform(try #require(quit.command))

    #expect(!cropt.application.isRunning)
  }

  @Test("The menu has groups, and every line has a symbol")
  func groups() async throws {
    let captures = [
      ["Capture Area", "Capture Window", "Capture Scrolling Content"],
      ["Capture Area with Self-Timer", "Capture Window with Self-Timer"],
    ]
    let rest = [["Settings…"], ["Quit Cropt"]]
    #expect(
      InMemoryCropt().controller.menuGroups.map { $0.map(\.title) }
        == captures + [["Open Board"]] + rest)

    let groups = try await openTwoEditors().controller.menuGroups
    let editors = ["Show Editor 1 (40 × 30)", "Show Editor 2 (20 × 10)"]
    let board = ["Open Board", "Add All Captures to Board"]
    #expect(groups.map { $0.map(\.title) } == captures + [board + editors] + rest)
    #expect(groups.joined().allSatisfy { $0.symbol != nil })
  }

  // MARK: Open Editors

  /// A Cropt with two open Editors, the second one in front.
  private func openTwoEditors() async throws -> InMemoryCropt {
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)]))
    await cropt.capture(CGRect(x: 0, y: 0, width: 40, height: 30))
    _ = try await cropt.editNewestThumbnail()
    await cropt.capture(CGRect(x: 0, y: 0, width: 20, height: 10))
    _ = try await cropt.editNewestThumbnail()
    return cropt
  }

  private func editorItems(in cropt: InMemoryCropt) -> [AppMenuItem] {
    cropt.controller.menuGroups.joined().filter { $0.title.contains("Editor") }
  }

  @Test("The menu lists the open Editors, and choosing one brings it to the front")
  func editors() async throws {
    let cropt = try await openTwoEditors()
    let first = try #require(cropt.editorWindows.open.first)
    #expect(
      editorItems(in: cropt).map(\.title) == [
        "Show Editor 1 (40 × 30)", "Show Editor 2 (20 × 10)",
      ])
    #expect(first.title == "Editor 1 (40 × 30)", "The window has the same name")

    await cropt.controller.perform(try #require(editorItems(in: cropt).first?.command))

    #expect(cropt.editorWindows.open.last?.id == first.id)

    await cropt.controller.perform(.close, in: first)
    #expect(editorItems(in: cropt).map(\.title) == ["Show Editor 2 (20 × 10)"])
  }

  @Test("Without Editors, the menu does not mention them")
  func noEditors() {
    #expect(editorItems(in: InMemoryCropt()).isEmpty)
  }

  @Test("Opening Cropt again brings the Editors forward and shows the settings")
  func openAgain() async throws {
    let cropt = try await openTwoEditors()
    cropt.editorWindows.otherAppComesForward()

    await cropt.controller.perform(.openAgain)

    #expect(cropt.editorWindows.inFront.count == 2)
    #expect(cropt.settingsWindow.isOpen)
  }
}
