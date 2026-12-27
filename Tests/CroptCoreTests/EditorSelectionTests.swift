import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Every kind that one drag draws has to pass these tests. Add the key of its tool to its group.
@MainActor
@Suite("Changing Annotations")
struct EditorSelectionTests {
  private nonisolated static let drawingKeys =
    shapeKeys + writingKeys + markingKeys + hidingKeys

  /// Arrow, line, rectangle and ellipse.
  private nonisolated static let shapeKeys = ["a", "l", "r", "e"]

  /// Text and Counter.
  private nonisolated static let writingKeys: [String] = []

  /// Pencil and highlighter. A Spotlight changes the whole image, so `EditorSpotlightTests` has it.
  private nonisolated static let markingKeys = ["p", "h"]

  /// Redaction.
  private nonisolated static let hidingKeys: [String] = []

  /// Where a test Annotation goes from and to. The first point is on every kind.
  private let start = CGPoint(x: 20, y: 20)
  private let end = CGPoint(x: 60, y: 40)
  private let cropt: InMemoryCropt

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 120, height: 80, blue: 90)]))
  }

  private func open() async throws -> Editor {
    let size = CGSize(width: 120, height: 80)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))
    return try await cropt.editNewestThumbnail()
  }

  /// An Editor with one filled Annotation, not selected, and the select tool.
  private func open(drawing key: String) async throws -> Editor {
    let editor = try await open()
    #expect(editor.chooseTool(withKey: key))
    editor.restyle {
      $0[.fill] = .filled
      $0.thickness = 6
    }
    editor.drag(from: start, to: end)
    editor.chooseTool(withKey: key)  // Clears the selection.
    editor.choose(.select)
    try #require(editor.content.annotations.count == 1)
    try #require(editor.selectedAnnotation == nil)
    return editor
  }

  private func export(_ editor: Editor) async throws -> [[KnownImage.Pixel]] {
    await cropt.controller.perform(.copy, in: editor)
    return try KnownImage.rows(of: KnownImage.decode(try #require(cropt.clipboard.png)))
  }

  /// The smallest rectangle around the pixels that the Annotations changed.
  private func changedArea(_ editor: Editor) async throws -> CGRect {
    var area = CGRect.null
    for (row, pixels) in try await export(editor).enumerated() {
      for (column, pixel) in pixels.enumerated()
      where pixel != KnownImage.Pixel(red: UInt8(column), green: UInt8(row), blue: 90) {
        area = area.union(CGRect(x: column, y: row, width: 1, height: 1))
      }
    }
    return area
  }

  private var middle: CGPoint { CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2) }

  // MARK: Every kind

  @Test(
    "Any Annotation can be selected with a click, which changes nothing", arguments: drawingKeys)
  func select(key: String) async throws {
    let editor = try await open(drawing: key)
    let before = editor.content

    editor.drag(from: middle, to: middle)

    #expect(editor.selectedAnnotation?.id == before.annotations[0].id)
    #expect(editor.content == before)
    editor.undo()
    #expect(editor.content.annotations.isEmpty, "The click was not a step to undo")
  }

  @Test("Any Annotation can be moved, in one step to undo", arguments: drawingKeys)
  func move(key: String) async throws {
    let editor = try await open(drawing: key)
    let before = try await changedArea(editor)

    editor.drag(from: middle, to: CGPoint(x: middle.x + 15, y: middle.y + 20))

    #expect(try await changedArea(editor) == before.offsetBy(dx: 15, dy: 20))
    editor.undo()
    #expect(try await changedArea(editor) == before)
    editor.redo()
    #expect(try await changedArea(editor) == before.offsetBy(dx: 15, dy: 20))
  }

  @Test("Any Annotation can be resized, in one step to undo", arguments: drawingKeys)
  func resize(key: String) async throws {
    let editor = try await open(drawing: key)
    let before = try await changedArea(editor)
    editor.drag(from: middle, to: middle)

    editor.drag(from: end, to: CGPoint(x: 100, y: 70))

    let after = try await changedArea(editor)
    #expect(abs(after.maxX - 100) <= 4 && abs(after.maxY - 70) <= 4)
    #expect(abs(after.minX - before.minX) <= 4 && abs(after.minY - before.minY) <= 4)
    editor.undo()
    #expect(try await changedArea(editor) == before)
  }

  // Nothing is black under a highlighter, so `EditorHighlighterTests` has its own test.
  @Test(
    "Any Annotation can get another colour, in one step to undo",
    arguments: drawingKeys.filter { $0 != "h" })
  func recolor(key: String) async throws {
    let editor = try await open(drawing: key)
    let before = try await export(editor)
    editor.drag(from: middle, to: middle)

    editor.restyle { $0.color = .black }

    #expect(try await export(editor)[30][40] == KnownImage.Pixel(red: 0, green: 0, blue: 0))
    editor.undo()
    #expect(try await export(editor) == before)
    #expect(editor.content.annotations.count == 1)
  }

  @Test("Any Annotation can be deleted, in one step to undo", arguments: drawingKeys)
  func delete(key: String) async throws {
    let editor = try await open(drawing: key)
    let before = try await export(editor)
    editor.drag(from: middle, to: middle)

    editor.deleteSelection()

    #expect(try await changedArea(editor) == .null)
    #expect(editor.selectedAnnotation == nil)
    editor.undo()
    #expect(try await export(editor) == before)
  }

  @Test("Any Annotation can be moved after the crop changed", arguments: drawingKeys)
  func moveAfterCrop(key: String) async throws {
    let editor = try await open(drawing: key)
    let before = try await changedArea(editor)
    editor.choose(.crop)
    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 75))
    editor.choose(.select)

    editor.drag(from: middle, to: CGPoint(x: middle.x + 10, y: middle.y + 10))
    editor.resetCrop()

    #expect(try await changedArea(editor) == before.offsetBy(dx: 10, dy: 10))
  }

  // MARK: Thickness and fill

  @Test("Thickness and fill change the selected Annotation and the next one")
  func thicknessAndFill() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "r")
    editor.restyle { $0.thickness = 2 }
    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 40, y: 40))
    let original = KnownImage.Pixel(red: 15, green: 25, blue: 90)
    #expect(try await export(editor)[25][15] == original)

    // What was just drawn is selected.
    editor.restyle { $0.thickness = 10 }
    #expect(try await export(editor)[25][15] != original)
    #expect(try await export(editor)[25][25] == KnownImage.Pixel(red: 25, green: 25, blue: 90))
    editor.restyle { $0[.fill] = .filled }
    #expect(try await export(editor)[25][25] != KnownImage.Pixel(red: 25, green: 25, blue: 90))

    editor.drag(from: CGPoint(x: 60, y: 10), to: CGPoint(x: 90, y: 40))
    #expect(try await export(editor)[25][75] != KnownImage.Pixel(red: 75, green: 25, blue: 90))
    #expect(editor.style.thickness == 10)
  }

  @Test("The toolbar follows the selected Annotation, or else the tool")
  func controls() async throws {
    let editor = try await open(drawing: "r")
    #expect(!editor.styleControls.hasColor, "Nothing is selected")

    editor.drag(from: middle, to: middle)
    #expect(editor.styleControls.hasColor)
    #expect(editor.styleControls.choices == [.fill])
    #expect(editor.style[.fill] == .filled)

    editor.chooseTool(withKey: "a")
    #expect(editor.styleControls.hasColor)
    #expect(editor.styleControls.choices.isEmpty)
    editor.choose(.crop)
    #expect(!editor.styleControls.hasColor)
  }

  @Test("Choosing the style it already has is not a change")
  func sameStyle() async throws {
    let editor = try await open(drawing: "r")
    editor.drag(from: middle, to: middle)
    let color = editor.style.color
    editor.restyle { $0.color = color }
    editor.undo()
    #expect(editor.content.annotations.isEmpty)
  }

  // MARK: Handles

  @Test("A box can be turned inside out from any handle, and never disappears")
  func crossOver() async throws {
    let editor = try await open(drawing: "r")
    editor.drag(from: middle, to: middle)
    editor.drag(from: CGPoint(x: 20, y: 30), to: CGPoint(x: 80, y: 30))
    #expect(try await changedArea(editor) == CGRect(x: 60, y: 20, width: 20, height: 20))

    editor.drag(from: CGPoint(x: 70, y: 40), to: CGPoint(x: 70, y: 20))
    #expect(try await changedArea(editor) == CGRect(x: 60, y: 20, width: 20, height: 1))
  }

  @Test("A line whose ends were dragged together can still be seen and taken hold of")
  func shortestLine() async throws {
    let editor = try await open(drawing: "l")
    editor.drag(from: middle, to: middle)
    editor.drag(from: end, to: start)
    #expect(try await changedArea(editor) != .null)
    #expect(editor.annotationPart(at: start, tolerance: 2) != nil)
  }

  @Test("A small Annotation moves from its middle, although its handles are near")
  func smallAnnotation() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "r")
    editor.restyle { $0[.fill] = .filled }
    editor.drag(from: CGPoint(x: 40, y: 40), to: CGPoint(x: 46, y: 46))
    editor.choose(.select)

    #expect(editor.press(at: CGPoint(x: 43, y: 43), tolerance: 14))
    editor.drag(to: CGPoint(x: 63, y: 43))
    editor.release()

    #expect(try await changedArea(editor) == CGRect(x: 60, y: 40, width: 6, height: 6))
  }

  @Test("What was just drawn can be corrected from its handles without changing the tool")
  func correctAfterDrawing() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "r")
    editor.restyle { $0[.fill] = .filled }
    editor.drag(from: start, to: end)

    #expect(editor.annotationPart(at: end, tolerance: 2) == .handle(.box(.bottomRight)))
    editor.drag(from: end, to: CGPoint(x: 70, y: 50))
    #expect(try await changedArea(editor) == CGRect(x: 20, y: 20, width: 50, height: 30))

    // Anywhere else, the tool draws, also on top of others.
    editor.drag(from: CGPoint(x: 30, y: 30), to: CGPoint(x: 40, y: 40))
    #expect(editor.content.annotations.count == 2)
  }

  @Test("Drawing past the edge of the crop stops there")
  func drawingStopsAtTheCrop() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "r")
    editor.drag(from: CGPoint(x: 100, y: 60), to: CGPoint(x: 500, y: 500))
    #expect(try await changedArea(editor) == CGRect(x: 100, y: 60, width: 20, height: 20))
  }

  @Test("Nothing is drawn outside the image, where it could not be seen")
  func drawingOutside() async throws {
    let editor = try await open()
    for key in Self.drawingKeys {
      editor.chooseTool(withKey: key)
      // Along the left margin, and straight down from the right edge.
      editor.drag(from: CGPoint(x: -20, y: 10), to: CGPoint(x: -10, y: 60))
      editor.undo()
      editor.chooseTool(withKey: key)
      editor.drag(from: CGPoint(x: 120, y: 10), to: CGPoint(x: 120, y: 60))
      let isVisible = try await changedArea(editor) != .null
      #expect(isVisible == editor.canUndo, "\(key)")
      editor.undo()
    }
  }

  @Test("An Annotation cannot be moved out of sight", arguments: drawingKeys)
  func moveOut(key: String) async throws {
    let editor = try await open(drawing: key)
    for corner in [CGPoint(x: 900, y: 900), CGPoint(x: -900, y: -900)] {
      editor.drag(from: middle, to: corner)
      #expect(try await changedArea(editor).width >= 10)
      editor.undo()
    }
  }

  @Test("A filled shape has no thickness to choose")
  func filledHasNoThickness() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "r")
    #expect(editor.styleControls.offersSizes(for: editor.style))
    editor.restyle { $0[.fill] = .filled }
    #expect(!editor.styleControls.offersSizes(for: editor.style))
    editor.chooseTool(withKey: "a")
    #expect(editor.styleControls.offersSizes(for: editor.style))
  }

  // MARK: Selecting

  @Test("A click takes the topmost Annotation, and a click on the image takes none")
  func topmost() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "r")
    editor.restyle { $0[.fill] = .filled }
    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 40, y: 40))
    editor.drag(from: CGPoint(x: 25, y: 15), to: CGPoint(x: 60, y: 45))
    editor.choose(.select)

    editor.drag(from: CGPoint(x: 32, y: 25), to: CGPoint(x: 32, y: 25))
    #expect(editor.selectedAnnotation?.id == editor.content.annotations[1].id)
    editor.drag(from: CGPoint(x: 17, y: 25), to: CGPoint(x: 17, y: 25))
    #expect(editor.selectedAnnotation?.id == editor.content.annotations[0].id)

    #expect(!editor.press(at: CGPoint(x: 100, y: 70), tolerance: 2), "The view pans")
    #expect(editor.selectedAnnotation == nil)
  }

  @Test("The inside of an outline is not part of it")
  func insideAnOutline() async throws {
    let editor = try await open()
    for key in ["r", "e"] {
      editor.chooseTool(withKey: key)
      editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 100, y: 70))
      editor.chooseTool(withKey: key)
    }
    editor.choose(.select)
    #expect(editor.annotationPart(at: CGPoint(x: 55, y: 40), tolerance: 2) == nil)
    #expect(editor.annotationPart(at: CGPoint(x: 11, y: 40), tolerance: 2) == .body)
  }

  @Test("Escape leaves the drag, then the tool, then the selection")
  func stepBack() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "r")
    editor.drag(from: start, to: end)
    let drawn = editor.content

    #expect(editor.press(at: end, tolerance: 2))
    editor.drag(to: CGPoint(x: 90, y: 70))
    editor.stepBack()
    #expect(editor.content == drawn)
    #expect(editor.tool.title == "Rectangle")
    #expect(editor.selectedAnnotation != nil)

    editor.stepBack()
    #expect(editor.tool == .select)
    #expect(editor.selectedAnnotation != nil)
    editor.stepBack()
    #expect(editor.selectedAnnotation == nil)
    #expect(editor.content == drawn)
  }

  @Test("Deleting without a selection changes nothing")
  func deleteNothing() async throws {
    let editor = try await open(drawing: "r")
    editor.deleteSelection()
    #expect(editor.content.annotations.count == 1)
  }

  @Test("While the user types, letters do not choose tools")
  func typing() async throws {
    let editor = try await open()
    editor.isTyping = true
    #expect(!editor.chooseTool(withKey: "r"))
    #expect(editor.tool == .select)
    editor.isTyping = false
    #expect(editor.chooseTool(withKey: "r"))
  }
}
