import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("File names")
struct FileNameTests {
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let settings = InMemorySettings()
  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(
      screen: screen, temporaryFiles: disk, saveFolders: folders, settings: settings)
  }

  /// The name of the file that saving gives with `pattern`.
  private func savedName(_ pattern: String) async throws -> String {
    cropt.controller.settings[.fileNamePattern] = pattern
    folders.files = [:]
    await cropt.capture()
    try await cropt.saveNewestThumbnail()
    let path = try #require(folders.files.keys.first)
    let folder = "/Users/me/Desktop/"
    #expect(path.hasPrefix(folder))
    return String(path.dropFirst(folder.count))
  }

  @Test("The pattern decides the name, also after Cropt restarts")
  func pattern() async throws {
    #expect(try await savedName("{time} shot {date}") == "14.05.09 shot 2026-12-27.png")

    let reopened = InMemoryCropt(settings: settings)
    #expect(reopened.controller.settings[.fileNamePattern] == "{time} shot {date}")
    reopened.controller.settings.reset(.fileNamePattern)
    #expect(reopened.controller.settings[.fileNamePattern] == "Cropt {date} at {time}")
  }

  @Test("The settings window shows an example of the name")
  func example() {
    #expect(cropt.controller.exampleFileName == "Cropt 2026-12-27 at 14.05.09.png")
    cropt.controller.settings[.fileNamePattern] = "a/b"
    #expect(cropt.controller.exampleFileName == "a-b.png")
  }

  @Test(
    "A pattern cannot leave the folder or make an odd file",
    arguments: [
      ("../../etc/passwd", "-..-etc-passwd.png"),
      ("/tmp/x", "-tmp-x.png"),
      ("..", "Cropt.png"),
      (".hidden", "hidden.png"),
      ("a:b", "a-b.png"),
      ("a\u{0}b\nc\u{7F}d\u{1B}", "abcd.png"),
      ("photo\u{202E}gpj.exe", "photogpj.exe.png"),
      ("  spaces  ", "spaces.png"),
      ("", "Cropt.png"),
      ("café 👩‍💻", "café 👩‍💻.png"),
    ])
  func safeNames(pattern: String, expected: String) async throws {
    #expect(try await savedName(pattern) == expected)
  }

  @Test("A very long pattern still gives a name that macOS accepts")
  func longName() async throws {
    let name = try await savedName(String(repeating: "é👩‍💻", count: 200))
    #expect(name.utf8.count <= 255)
    #expect(name.hasPrefix("é👩‍💻é"))
    #expect(name.hasSuffix("é.png") || name.hasSuffix("👩‍💻.png"), "No character is cut in half")
  }

  @Test("A dragged file has the same name as a saved one, and two Thumbnails never share a file")
  func draggedNames() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 10, height: 10))
    await cropt.capture(CGRect(x: 0, y: 0, width: 20, height: 10))
    let ids = cropt.quickAccess.thumbnails.map(\.id)

    let first = try #require(cropt.controller.fileForDragging(ids[0]))
    let second = try #require(cropt.controller.fileForDragging(ids[1]))

    #expect(first.lastPathComponent == "Cropt 2026-12-27 at 14.05.09.png")
    #expect(second.lastPathComponent == "Cropt 2026-12-27 at 14.05.09.png")
    #expect(second != first)
    #expect(try KnownImage.decode(try #require(disk.files[first])).width == 10)
    #expect(try KnownImage.decode(try #require(disk.files[second])).width == 20)
    #expect(cropt.controller.fileForDragging(ids[1]) == second, "Dragging again reuses the file")
  }

  @Test("After the name changed, closing the Thumbnail deletes the old temporary file too")
  func renamedDrag() async throws {
    await cropt.capture()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    let old = try #require(cropt.controller.fileForDragging(id))
    cropt.controller.settings[.fileNamePattern] = "new"

    let file = try #require(cropt.controller.fileForDragging(id))

    #expect(file.lastPathComponent == "new.png")
    #expect(disk.files[old] != nil, "The app that got the first drag may still read it")

    await cropt.controller.perform(.close, on: id)
    #expect(disk.files.isEmpty)
  }
}
