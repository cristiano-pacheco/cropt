import CoreGraphics
import CroptCore
import Testing

/// What the bars of the Editor offer.
@MainActor
@Suite("The bars of the Editor")
struct EditorLayoutTests {
  private let retina = Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2)
  private let cropt: InMemoryCropt

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [
        1: try KnownImage.make(width: 120, height: 80, blue: 90),
        2: try KnownImage.make(width: 200, height: 100),
      ]))
  }

  @Test("The tools are in one row, each with its own key, and the crop is apart")
  func tools() {
    #expect(EditorTool.groups.first == [.crop])
    #expect(String(EditorTool.marking.map(\.key)) == "vrfelatbsnph")
    #expect(Set(EditorTool.all.map(\.key)).count == EditorTool.all.count)
  }

  @Test("Each kind offers at most a colour, one size and one form")
  func slots() async throws {
    let editor = try await cropt.edit(width: 120, height: 80)
    for tool in EditorTool.marking {
      editor.choose(tool)
      let controls = editor.styleControls
      let sizes = (controls.sizes == nil ? 0 : 1) + (controls.sizeChoice == nil ? 0 : 1)
      #expect(sizes <= 1, "\(tool.title)")
      let shown = [controls.sizeChoice, controls.formChoice].compactMap(\.self)
      #expect(Set(shown) == Set(controls.choices), "\(tool.title) has a choice without a place")
    }
  }

  @Test("The advice of a Redaction leads to the filled rectangle")
  func advice() async throws {
    let editor = try await cropt.edit(width: 120, height: 80)
    #expect(editor.styleControls.advice == nil)
    editor.chooseTool(withKey: "b")
    let advice = try #require(editor.styleControls.advice)
    #expect(advice.tool.key == "f")
  }

  @Test("Each style of an arrow has its own picture, and a Redaction leaves it to a symbol")
  func examples() async throws {
    let editor = try await cropt.edit(width: 120, height: 80)
    func example(of option: AnnotationChoice.Option, for choice: AnnotationChoice) -> CGImage? {
      editor.example(
        of: option, for: choice, size: CGSize(width: 50, height: 20), scale: 2, thickness: 6,
        color: .black)
    }
    editor.chooseTool(withKey: "a")
    let choice = try #require(editor.styleControls.formChoice)
    let pictures = try choice.options.map {
      try KnownImage.alphas(of: try #require(example(of: $0, for: choice)))
    }
    #expect(pictures.count == 3)
    #expect(Set(pictures).count == 3)
    #expect(pictures.allSatisfy { $0.count == 40 && $0[0].count == 100 })

    editor.chooseTool(withKey: "b")
    let method = try #require(editor.styleControls.formChoice)
    #expect(example(of: method.options[0], for: method) == nil)
  }

  @Test("A Pin from the Editor shows the edited image at its size on screen, and nothing closes")
  func pin() async throws {
    await cropt.capture(CGRect(x: 0, y: 0, width: 100, height: 50), on: retina)
    let editor = try await cropt.editNewestThumbnail()
    editor.choose(.crop)
    editor.drag(from: CGPoint(x: 20, y: 10), to: CGPoint(x: 80, y: 50))

    await cropt.controller.perform(.pin(on: retina), in: editor)

    let pin = try #require(cropt.pins.pins.first)
    #expect(pin.sizeOnScreen == CGSize(width: 30, height: 20))
    #expect(pin.display == retina)
    let rows = try KnownImage.rows(of: pin.image)
    #expect(rows.count == 40)
    #expect(rows.first?.first == KnownImage.Pixel(red: 20, green: 10, blue: 0))
    #expect(editor.pinCount == 1)
    #expect(editor.runningAction == nil)
    #expect(editor.hasUnexportedChanges, "A Pin is not a kept copy")
  }
}
