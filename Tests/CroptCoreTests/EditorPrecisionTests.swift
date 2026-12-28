import CoreGraphics
import CroptCore
import Testing

/// Correcting a mark: the keys held during a drag, copies, the order and the arrow keys.
@MainActor
@Suite("Precision in the Editor")
struct EditorPrecisionTests {
  private let cropt: InMemoryCropt

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 200, height: 100, blue: 90)]))
  }

  private func open(_ key: String) async throws -> Editor {
    let editor = try await cropt.edit(width: 200, height: 100)
    editor.chooseTool(withKey: key)
    return editor
  }

  private func handles(_ editor: Editor) throws -> [CGPoint] {
    try #require(editor.content.annotations.last).handles.map(\.position)
  }

  private func box(_ editor: Editor, _ index: Int = 0) -> CGRect {
    let all = editor.content.annotations
    return all.indices.contains(index) ? all[index].selectionFrame ?? .null : .null
  }

  /// Draws a filled rectangle, which is selected then.
  private func drawBox(_ box: CGRect, in editor: Editor) {
    editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
  }

  // MARK: ⇧

  @Test(
    "⇧ turns a new line in steps of 45°",
    arguments: [
      (CGPoint(x: 150, y: 58), CGPoint(x: 150, y: 50)),
      (CGPoint(x: 104, y: 10), CGPoint(x: 100, y: 10)),
      (CGPoint(x: 130, y: 76), CGPoint(x: 128, y: 78)),
      (CGPoint(x: 70, y: 24), CGPoint(x: 72, y: 22)),
    ])
  func lineSteps(pointer: CGPoint, end: CGPoint) async throws {
    let editor = try await open("l")
    #expect(editor.press(at: CGPoint(x: 100, y: 50), tolerance: 2))
    editor.drag(to: pointer, with: .shift)
    #expect(try handles(editor) == [CGPoint(x: 100, y: 50), end])

    // Pressed and released on the way, while the pointer rests.
    editor.drag(to: pointer)
    #expect(try handles(editor)[1] == pointer)
    editor.drag(to: pointer, with: .shift)
    editor.release()
    #expect(try handles(editor)[1] == end)
  }

  @Test("A line in steps of 45° stays in the image")
  func lineInside() async throws {
    let editor = try await open("a")
    _ = editor.press(at: CGPoint(x: 100, y: 50), tolerance: 2)
    editor.drag(to: CGPoint(x: 190, y: 150), with: .shift)
    #expect(try handles(editor)[1] == CGPoint(x: 150, y: 100))
  }

  @Test("⇧ makes a new box a square, in every direction and inside the image")
  func square() async throws {
    let editor = try await open("f")
    for (pointer, square) in [
      (CGPoint(x: 140, y: 60), CGRect(x: 100, y: 50, width: 40, height: 40)),
      (CGPoint(x: 90, y: 20), CGRect(x: 70, y: 20, width: 30, height: 30)),
      (CGPoint(x: 190, y: 60), CGRect(x: 100, y: 50, width: 50, height: 50)),
    ] {
      _ = editor.press(at: CGPoint(x: 100, y: 50), tolerance: 2)
      editor.drag(to: pointer, with: .shift)
      #expect(box(editor) == square)
      editor.release()
      editor.undo()
    }
  }

  @Test("⇧ keeps the proportions of an old box, from a corner and from an edge")
  func proportions() async throws {
    let editor = try await open("f")
    drawBox(CGRect(x: 40, y: 40, width: 40, height: 20), in: editor)

    _ = editor.press(at: CGPoint(x: 80, y: 60), tolerance: 2)
    editor.drag(to: CGPoint(x: 100, y: 62), with: .shift)
    #expect(box(editor) == CGRect(x: 40, y: 40, width: 60, height: 30))
    editor.release()
    editor.undo()

    _ = editor.press(at: CGPoint(x: 80, y: 50), tolerance: 2)
    editor.drag(to: CGPoint(x: 120, y: 50), with: .shift)
    #expect(box(editor) == CGRect(x: 40, y: 30, width: 80, height: 40))
  }

  @Test("⇧ moves only across or only down")
  func straightMove() async throws {
    let editor = try await open("f")
    drawBox(CGRect(x: 40, y: 40, width: 40, height: 20), in: editor)
    _ = editor.press(at: CGPoint(x: 60, y: 50), tolerance: 2)
    editor.drag(to: CGPoint(x: 90, y: 60), with: .shift)
    #expect(box(editor).origin == CGPoint(x: 70, y: 40))
    editor.drag(to: CGPoint(x: 65, y: 70), with: .shift)
    #expect(box(editor).origin == CGPoint(x: 40, y: 60))
  }

  // MARK: Copies

  @Test("⌥ moves a copy, also when the key comes and goes during the drag")
  func optionCopies() async throws {
    let editor = try await open("f")
    let first = CGRect(x: 40, y: 40, width: 40, height: 20)
    drawBox(first, in: editor)
    let original = editor.selectedAnnotation?.id

    _ = editor.press(at: CGPoint(x: 60, y: 50), tolerance: 2)
    editor.drag(to: CGPoint(x: 100, y: 50))
    #expect(editor.content.annotations.count == 1)
    editor.drag(to: CGPoint(x: 100, y: 50), with: .option)
    #expect(editor.content.annotations.count == 2)
    editor.drag(to: CGPoint(x: 100, y: 50))
    #expect(editor.content.annotations.count == 1)
    #expect(editor.selectedAnnotation?.id == original)
    editor.drag(to: CGPoint(x: 110, y: 50), with: .option)
    editor.release()

    #expect(box(editor) == first)
    #expect(box(editor, 1) == first.offsetBy(dx: 50, dy: 0))
    #expect(editor.selectedAnnotation?.id == editor.content.annotations.last?.id)
    #expect(editor.selectedAnnotation?.id != original)
    editor.undo()
    #expect(editor.content.annotations.count == 1, "One step")
  }

  @Test("Duplicate puts a selected copy beside the mark, and inside the image")
  func duplicate() async throws {
    let editor = try await open("f")
    drawBox(CGRect(x: 40, y: 40, width: 40, height: 20), in: editor)
    editor.duplicateSelection()
    #expect(box(editor, 1) == CGRect(x: 52, y: 52, width: 40, height: 20))
    #expect(editor.selectedAnnotation?.id == editor.content.annotations.last?.id)
    editor.undo()
    #expect(editor.content.annotations.count == 1)

    editor.choose(.select)
    editor.choose(try #require(EditorTool.all.first { $0.key == "f" }))
    drawBox(CGRect(x: 180, y: 80, width: 20, height: 20), in: editor)
    editor.duplicateSelection()
    #expect(box(editor, 2) == CGRect(x: 168, y: 68, width: 20, height: 20))
  }

  @Test("A copied Counter has the next number")
  func duplicateCounter() async throws {
    let editor = try await open("n")
    editor.drag(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 50, y: 50))
    editor.duplicateSelection()
    #expect(editor.content.annotations.count == 2)
    #expect(editor.content.annotations.first?.id != editor.content.annotations.last?.id)
  }

  // MARK: The order

  @Test("A mark can go to the front and to the back")
  func order() async throws {
    let editor = try await open("f")
    drawBox(CGRect(x: 10, y: 10, width: 30, height: 30), in: editor)
    drawBox(CGRect(x: 100, y: 10, width: 30, height: 30), in: editor)
    let ids = editor.content.annotations.map(\.id)
    try #require(ids.count == 2)
    #expect(editor.select(at: CGPoint(x: 20, y: 20), tolerance: 2))
    #expect(editor.isSelectionAtBack && !editor.isSelectionInFront)

    editor.bringSelectionToFront()
    #expect(editor.content.annotations.map(\.id) == [ids[1], ids[0]])
    #expect(editor.selectedAnnotation?.id == ids[0])
    editor.sendSelectionToBack()
    #expect(editor.content.annotations.map(\.id) == ids)
    editor.undo()
    #expect(editor.content.annotations.map(\.id) == [ids[1], ids[0]])
    #expect(!editor.select(at: CGPoint(x: 70, y: 80), tolerance: 2))
  }

  // MARK: The arrow keys

  @Test("Arrow keys within a second are one step to undo")
  func nudge() async throws {
    let editor = try await open("f")
    let first = CGRect(x: 40, y: 40, width: 40, height: 20)
    drawBox(first, in: editor)
    editor.nudgeSelection(by: CGVector(dx: 1, dy: 0), at: 10)
    editor.nudgeSelection(by: CGVector(dx: 10, dy: 0), at: 10.9)
    editor.nudgeSelection(by: CGVector(dx: 0, dy: -1), at: 11.8)
    #expect(box(editor) == first.offsetBy(dx: 11, dy: -1))
    editor.nudgeSelection(by: CGVector(dx: 0, dy: 1), at: 13)

    editor.undo()
    #expect(box(editor) == first.offsetBy(dx: 11, dy: -1))
    editor.undo()
    #expect(box(editor) == first)
    editor.nudgeSelection(by: CGVector(dx: 1, dy: 0), at: 13.1)
    editor.undo()
    #expect(box(editor) == first, "Undo ends a step")
  }

  // MARK: Drawing tools

  @Test("With a drawing tool, the selected mark moves and a press elsewhere draws")
  func drawingToolMoves() async throws {
    let editor = try await open("f")
    drawBox(CGRect(x: 40, y: 40, width: 40, height: 20), in: editor)
    #expect(editor.annotationPart(at: CGPoint(x: 60, y: 50), tolerance: 2) == .body)
    drawBox(CGRect(x: 60, y: 50, width: 10, height: 10), in: editor)
    #expect(editor.content.annotations.count == 1)
    #expect(box(editor) == CGRect(x: 50, y: 50, width: 40, height: 20))

    drawBox(CGRect(x: 120, y: 20, width: 40, height: 40), in: editor)
    #expect(editor.content.annotations.count == 2)
    // The first one is not selected any more.
    #expect(editor.annotationPart(at: CGPoint(x: 70, y: 60), tolerance: 2) == nil)
    drawBox(CGRect(x: 70, y: 60, width: 10, height: 10), in: editor)
    #expect(editor.content.annotations.count == 3)
  }

  @Test("With the text tool, a drag moves the selected text and a click writes in it")
  func textToolMoves() async throws {
    let editor = try await open("t")
    editor.drag(from: CGPoint(x: 60, y: 50), to: CGPoint(x: 60, y: 50))
    editor.write("Hello")
    editor.finishTyping()
    let place = box(editor)
    let middle = CGPoint(x: place.midX, y: place.midY)

    editor.drag(from: middle, to: CGPoint(x: middle.x + 20, y: middle.y))
    #expect(!editor.isTyping)
    #expect(box(editor) == place.offsetBy(dx: 20, dy: 0))
    editor.drag(
      from: CGPoint(x: middle.x + 20, y: middle.y), to: CGPoint(x: middle.x + 20, y: middle.y))
    #expect(editor.isTyping)
  }

  @Test("The pencil always draws, also on its own strokes")
  func pencil() async throws {
    let editor = try await open("p")
    editor.drag(from: CGPoint(x: 40, y: 40), to: CGPoint(x: 100, y: 40))
    editor.drag(from: CGPoint(x: 50, y: 40), to: CGPoint(x: 100, y: 80))
    #expect(editor.content.annotations.count == 2)
  }
}
