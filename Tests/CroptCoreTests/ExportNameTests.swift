import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("The @2x suffix and asked names")
struct ExportNameTests {
  private static let retina = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2)
  private static let folder = "/Users/me/Desktop/"
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let cropt: InMemoryCropt
  private var settings: AppSettings { cropt.controller.settings }

  init() throws {
    let screen = InMemoryScreen(images: [
      1: try KnownImage.make(width: 100, height: 50),
      2: try KnownImage.make(width: 200, height: 100),
    ])
    cropt = InMemoryCropt(screen: screen, temporaryFiles: disk, saveFolders: folders)
  }

  /// The names of the saved files, in alphabetical order.
  private var savedNames: [String] {
    folders.files.keys.map { String($0.dropFirst(Self.folder.count)) }.sorted()
  }

  // MARK: @2x

  @Test("The suffix marks files with two pixels per point, however they leave Cropt")
  func suffix() async throws {
    settings[.addsRetinaSuffix] = true
    settings[.fileNamePattern] = "shot"
    await cropt.capture(on: Self.retina)
    try await cropt.saveNewestThumbnail()
    try await cropt.saveNewestThumbnail()
    let id = try #require(cropt.quickAccess.thumbnails.last?.id)
    let dragged = try #require(cropt.controller.fileForDragging(id))
    let editor = try await cropt.editNewestThumbnail()
    await cropt.controller.perform(.save, in: editor)

    // Tools look for the suffix right before the extension, so the number comes first.
    #expect(savedNames == ["shot 2@2x.png", "shot 3@2x.png", "shot@2x.png"])
    #expect(dragged.lastPathComponent == "shot@2x.png")
  }

  @Test("A file with one pixel per point never gets the suffix", arguments: [true, false])
  func noSuffix(isRetina: Bool) async throws {
    settings[.addsRetinaSuffix] = true
    settings[.fileNamePattern] = "shot"
    settings[.scalesTo1x] = isRetina
    if isRetina { await cropt.capture(on: Self.retina) } else { await cropt.capture() }

    try await cropt.saveNewestThumbnail()

    #expect(savedNames == ["shot.png"])
  }

  @Test("The suffix is off until the user turns it on, and is never written twice")
  func suffixOnce() async throws {
    settings[.fileNamePattern] = "shot@2x"
    await cropt.capture(on: Self.retina)
    try await cropt.saveNewestThumbnail()
    settings[.fileNamePattern] = "shot"
    try await cropt.saveNewestThumbnail()
    settings[.addsRetinaSuffix] = true
    settings[.fileNamePattern] = "other@2x"
    try await cropt.saveNewestThumbnail()

    #expect(savedNames == ["other@2x.png", "shot.png", "shot@2x.png"])
  }

  @Test("The longest name with a number and the suffix still fits on a Mac")
  func longest() async throws {
    settings[.addsRetinaSuffix] = true
    settings[.fileNamePattern] = String(repeating: "é", count: 300)
    await cropt.capture(on: Self.retina)

    try await cropt.saveNewestThumbnail()

    let name = try #require(savedNames.first)
    #expect(name.hasSuffix("é@2x.png"))
    #expect(name.utf8.count <= 245, "It leaves room for a number")
  }

  // MARK: Asking

  @Test("Cropt asks for a name once for each Capture, and every way out uses it")
  func asks() async throws {
    settings[.asksForName] = true
    cropt.namePrompt.answer = "Login page"
    await cropt.capture()

    try await cropt.saveNewestThumbnail()
    let id = try #require(cropt.quickAccess.thumbnails.last?.id)
    let dragged = try #require(cropt.controller.fileForDragging(id))
    let editor = try await cropt.editNewestThumbnail()
    await cropt.controller.perform(.save, in: editor)

    #expect(cropt.namePrompt.suggestions == ["Cropt 2026-12-27 at 14.05.09"])
    #expect(savedNames == ["Login page 2.png", "Login page.png"])
    #expect(dragged.lastPathComponent == "Login page.png")
  }

  @Test("Without an answer, the Capture keeps the usual name", arguments: [nil, "", "  \n"])
  func noAnswer(answer: String?) async throws {
    settings[.asksForName] = true
    cropt.namePrompt.answer = answer
    await cropt.capture()

    try await cropt.saveNewestThumbnail()

    #expect(savedNames == ["Cropt 2026-12-27 at 14.05.09.png"])
  }

  @Test("Confirming the suggestion unchanged keeps following the pattern")
  func confirmedSuggestion() async throws {
    settings[.asksForName] = true
    cropt.namePrompt.answer = "Cropt 2026-12-27 at 14.05.09"
    await cropt.capture()
    settings[.fileNamePattern] = "new"

    try await cropt.saveNewestThumbnail()

    #expect(savedNames == ["new.png"])
  }

  @Test(
    "An asked name is as safe as a pattern",
    arguments: [
      ("../../etc/passwd", "-..-etc-passwd.png"),
      ("/tmp/x", "-tmp-x.png"),
      (".hidden", "hidden.png"),
      ("a\u{0}b\nc", "abc.png"),
      ("photo\u{202E}gpj", "photogpj.png"),
      ("..", "Cropt.png"),
      ("{date}", "{date}.png"),
      ("report.png", "report.png"),
      ("report.JPEG", "report.png"),
      (".png", "png.png"),
      ("v1.2", "v1.2.png"),
    ])
  func safeNames(answer: String, expected: String) async throws {
    settings[.asksForName] = true
    cropt.namePrompt.answer = answer
    await cropt.capture()

    try await cropt.saveNewestThumbnail()

    #expect(savedNames == [expected])
  }

  @Test("An asked name never replaces a file")
  func neverOverwrites() async throws {
    let old = Data("the user's own file".utf8)
    folders.files = [Self.folder + "Mine.png": old]
    settings[.asksForName] = true
    cropt.namePrompt.answer = "mine"
    await cropt.capture()

    try await cropt.saveNewestThumbnail()

    #expect(savedNames == ["Mine.png", "mine 2.png"])
    #expect(folders.files[Self.folder + "Mine.png"] == old)
  }

  @Test("The question comes after the Capture, and is off until the user turns it on")
  func order() async throws {
    await cropt.capture()
    #expect(cropt.namePrompt.suggestions.isEmpty)

    settings[.asksForName] = true
    cropt.namePrompt.whileAsking = {
      #expect(cropt.quickAccess.thumbnails.count == 1, "The new one waits for its name")
    }
    await cropt.capture()
    #expect(cropt.quickAccess.thumbnails.count == 2)

    cropt.user.selection = nil
    await cropt.controller.perform(.captureArea)
    #expect(cropt.namePrompt.suggestions.count == 1, "Nothing was captured, so nothing is named")
  }
}
