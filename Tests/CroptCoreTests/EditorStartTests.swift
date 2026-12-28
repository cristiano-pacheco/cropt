import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("How the Editor starts")
struct EditorStartTests {
  private let screen: InMemoryScreen
  private let store = InMemorySettings()

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
  }

  private func openEditor(in cropt: InMemoryCropt) async throws -> Editor {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50))
    return try await cropt.editNewestThumbnail()
  }

  @Test("Until the user chooses otherwise, nothing is drawn by accident")
  func defaults() async throws {
    let editor = try await openEditor(in: InMemoryCropt(screen: screen))
    #expect(editor.tool == .select)

    editor.chooseTool(withKey: "r")
    #expect(editor.style.color == .red)
    #expect(editor.style.leastOutline == 0.5, "Half a point")
  }

  @Test("The Editor starts with the chosen tool, colour and size, also after a restart")
  func chosen() async throws {
    let rectangle = try #require(EditorTool.all.first { $0.key == "r" })
    let blue = try #require(AnnotationColor.palette.first { $0.name == "Blue" }).color
    let settings = InMemoryCropt(settings: store).controller.settings
    settings.editorStartingTool = rectangle
    settings[.editorColor] = blue
    settings[.editorStep] = .extraLarge

    let editor = try await openEditor(in: InMemoryCropt(screen: screen, settings: store))
    #expect(editor.tool == rectangle)
    // What the first drag draws, without touching the toolbar.
    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 60, y: 40))

    let drawn = try #require(editor.content.annotations.first)
    #expect(drawn.style.color == blue)
    #expect(drawn.style.thickness == 4, "2.25 × 0.6 × 3, the unit of a small image")
  }

  @Test("Text and Counters start with the chosen colour, and with sizes of their own")
  func writing() async throws {
    let cropt = InMemoryCropt(screen: screen, settings: store)
    cropt.controller.settings[.editorColor] = .black
    cropt.controller.settings[.editorStep] = .extraSmall

    let editor = try await openEditor(in: cropt)

    for key in ["t", "n"] {
      editor.chooseTool(withKey: key)
      #expect(editor.style.color == .black)
      #expect(editor.style.thickness > 4)
    }
    // From then on, each keeps its own.
    editor.restyle { $0.color = .red }
    editor.chooseTool(withKey: "t")
    #expect(editor.style.color == .black)
  }

  @Test("The pencil starts as the user chose, and the highlighter keeps its own style")
  func marking() async throws {
    let highlighter = try #require(EditorTool.all.first { $0.key == "h" })
    let settings = InMemoryCropt(settings: store).controller.settings
    settings.editorStartingTool = highlighter
    settings[.editorColor] = .black
    settings[.editorStep] = .extraSmall

    let editor = try await openEditor(in: InMemoryCropt(screen: screen, settings: store))

    #expect(editor.tool == highlighter)
    #expect(editor.style.color == AnnotationColor.palette.first { $0.name == "Yellow" }?.color)
    #expect(editor.style.thickness == 5)
    editor.chooseTool(withKey: "p")
    #expect(editor.style.color == .black)
    #expect(editor.style.thickness == 1)
  }

  @Test("What the user changes in one Editor does not change how the next one starts")
  func oneEditorOnly() async throws {
    let cropt = InMemoryCropt(screen: screen)
    let first = try await openEditor(in: cropt)
    first.chooseTool(withKey: "a")
    first.restyle { $0.color = .black }

    let second = try await openEditor(in: cropt)

    #expect(second.tool == .select)
    second.chooseTool(withKey: "a")
    #expect(second.style.color == .red)
  }

  @Test("Every tool of the toolbar can be the first one, except the crop")
  func offeredTools() {
    let offered = EditorTool.startingGroups.flatMap(\.self)

    #expect(offered == EditorTool.all.filter { $0 != .crop })
  }

  @Test("A tool that no longer exists counts as never chosen")
  func missingTool() async throws {
    store.set(Data(#""Stamp""#.utf8), for: "editorTool")

    let editor = try await openEditor(in: InMemoryCropt(screen: screen, settings: store))

    #expect(editor.tool == .select)
  }
}
