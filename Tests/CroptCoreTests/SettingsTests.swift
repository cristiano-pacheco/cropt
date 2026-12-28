import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Settings")
struct SettingsTests {
  private let cropt = InMemoryCropt()

  @Test("The menu opens the settings window")
  func openFromMenu() async throws {
    let item = try #require(cropt.controller.menuGroups.joined().first { $0.title == "Settings…" })
    #expect(!cropt.settingsWindow.isOpen)

    await cropt.controller.perform(try #require(item.command))

    #expect(cropt.settingsWindow.isOpen)
  }

  @Test("The user can choose the folder before saving anything")
  func chooseFolder() async {
    cropt.saveFolders.choice = "/Users/me/Pictures"

    await cropt.controller.chooseSaveFolder()

    #expect(cropt.controller.settings[.saveFolder]?.path == "/Users/me/Pictures")
  }

  @Test("Cancelling the folder question keeps the folder")
  func cancelChoosing() async {
    await cropt.controller.chooseSaveFolder()
    cropt.saveFolders.choice = nil

    await cropt.controller.chooseSaveFolder()

    #expect(cropt.controller.settings[.saveFolder]?.path == "/Users/me/Desktop")
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("A setting this version cannot read counts as never changed")
  func unreadable() {
    let store = InMemorySettings()
    store.set(Data(#""webp""#.utf8), for: "imageFormat")

    #expect(InMemoryCropt(settings: store).controller.settings[.imageFormat] == .png)
  }
}
