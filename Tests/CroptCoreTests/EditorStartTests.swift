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

  @Test("The first Editor ever starts with a red arrow of medium size")
  func defaults() async throws {
    let editor = try await openEditor(in: InMemoryCropt(screen: screen, settings: store))

    #expect(editor.tool.key == "a")
    #expect(editor.style.color == .red)
    #expect(editor.style[.arrow] == .tapered)
    #expect(editor.sizeTitle == "Medium")
    #expect(editor.style.leastOutline == 0.5, "Half a point")
  }

  @Test("The Editor starts with the chosen tool, colour and size, also after a restart")
  func chosen() async throws {
    let rectangle = try #require(EditorTool.all.first { $0.key == "r" })
    let blue = try #require(AnnotationColor.palette.first { $0.name == "Blue" }).color
    let settings = InMemoryCropt(settings: store).controller.settings
    settings.editorFixedTool = rectangle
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
    settings.editorFixedTool = highlighter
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

  @Test("The next Editor starts as the user left the last one, also after a restart")
  func remembered() async throws {
    let first = try await openEditor(in: InMemoryCropt(screen: screen, settings: store))
    first.restyle {
      $0.color = .black
      $0[.arrow] = .double
    }
    let large = try #require(first.styleControls.sizes?.options.last)
    first.restyle { $0.thickness = large.value }
    first.chooseTool(withKey: "t")
    first.restyle {
      $0[.textStyle] = .plainLetters
      $0.thickness = 24
    }
    first.chooseTool(withKey: "n")
    first.chooseTool(withKey: "c")
    first.applyCrop()

    let next = try await openEditor(in: InMemoryCropt(screen: screen, settings: store))

    #expect(next.tool.key == "n", "Crop is never the start")
    next.chooseTool(withKey: "a")
    #expect(next.style.color == .black)
    #expect(next.style[.arrow] == .double)
    #expect(next.sizeTitle == large.title)
    next.chooseTool(withKey: "l")
    #expect(next.style.color == .black, "It shares the colour")
    #expect(next.sizeTitle == "Medium")
    next.chooseTool(withKey: "t")
    #expect(next.style[.textStyle] == .plainLetters)
    #expect(next.sizeTitle == "24 pt")
  }

  @Test("The size is remembered as a step, so it fits an image of another size")
  func rememberedStep() async throws {
    let first = try await openEditor(in: InMemoryCropt(screen: screen, settings: store))
    first.restyle { $0.thickness = first.styleControls.sizes?.options.last?.value ?? 0 }

    let retina = InMemoryScreen(images: [1: try KnownImage.make(width: 200, height: 100)])
    let cropt = InMemoryCropt(screen: retina, settings: store)
    await cropt.capture(
      CGRect(x: 0, y: 0, width: 100, height: 50),
      on: Display(id: 1, size: CGSize(width: 100, height: 50), scale: 2))
    let next = try await cropt.editNewestThumbnail()

    #expect(next.sizeTitle == "Extra large")
    #expect(next.style.thickness > 1.5 * first.style.thickness)
  }

  @Test("Escape leaves the tool, but the next Editor still starts with it")
  func escape() async throws {
    let cropt = InMemoryCropt(screen: screen, settings: store)
    let first = try await openEditor(in: cropt)
    first.chooseTool(withKey: "l")
    first.stepBack()
    #expect(first.tool == .select)

    #expect(try await openEditor(in: cropt).tool.key == "l")
  }

  @Test("A fixed tool wins over the last one, and can be taken back")
  func fixed() async throws {
    let cropt = InMemoryCropt(screen: screen, settings: store)
    cropt.controller.settings.editorFixedTool = EditorTool.all.first { $0.key == "r" }
    let first = try await openEditor(in: cropt)
    #expect(first.tool.key == "r")
    first.chooseTool(withKey: "l")

    #expect(try await openEditor(in: cropt).tool.key == "r")
    cropt.controller.settings.editorFixedTool = nil
    #expect(try await openEditor(in: cropt).tool.key == "l")
  }

  @Test("A colour and a size from the settings count for every kind again")
  func settingsWin() async throws {
    let cropt = InMemoryCropt(screen: screen, settings: store)
    let first = try await openEditor(in: cropt)
    first.chooseTool(withKey: "n")
    first.restyle {
      $0.color = .red
      $0.thickness = first.styleControls.sizes?.options.first?.value ?? 0
    }
    cropt.controller.settings.chooseEditorColor(.black)
    cropt.controller.settings.chooseEditorStep(.extraLarge)

    let next = try await openEditor(in: cropt)

    #expect(next.style.color == .black)
    #expect(next.sizeTitle == "Extra large")
    next.chooseTool(withKey: "h")
    #expect(next.style.color != .black, "The highlighter keeps its own colour")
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

    #expect(editor.tool.key == "a")
  }
}
