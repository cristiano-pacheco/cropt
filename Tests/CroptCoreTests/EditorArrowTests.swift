import CoreGraphics
import CroptCore
import Testing

/// The measures of an arrow, its bend, and the outline and shadow of marks.
@MainActor
@Suite("Arrows, their sizes and their outline")
struct EditorArrowTests {
  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt

  init() throws {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    screen = InMemoryScreen(images: [
      1: try KnownImage.make(width: 260, height: 160, filledWith: white, in: space)
    ])
    cropt = InMemoryCropt(screen: screen)
  }

  /// An Editor in which one arrow was drawn and is selected. It has no outline.
  private func open(
    from start: CGPoint = CGPoint(x: 20, y: 80), to end: CGPoint = CGPoint(x: 220, y: 80),
    _ form: AnnotationChoice.Option = .tapered
  ) async throws -> Editor {
    let editor = try await cropt.edit(width: 260, height: 160)
    editor.chooseTool(withKey: "a")
    editor.restyle {
      $0.thickness = 10
      $0.leastOutline = nil
      $0[.arrow] = form
    }
    editor.drag(from: start, to: end)
    return editor
  }

  private func arrow(in editor: Editor) throws -> any Annotation {
    try #require(editor.content.annotations.first)
  }

  /// How far the arrow reaches down from its middle line, `distance` from its start.
  private func halfWidth(at distance: CGFloat, of arrow: any Annotation) throws -> CGFloat {
    let start = try #require(arrow.handles.first).position
    return try #require(
      stride(from: 0, to: 20, by: 0.02).first {
        !arrow.contains(CGPoint(x: start.x + distance, y: start.y + $0), tolerance: 0)
      })
  }

  // MARK: Shape

  @Test("A tapered arrow has the measures of the design")
  func tapered() async throws {
    let arrow = try arrow(in: await open())

    #expect(abs(arrow.bounds.minX - 20) < 0.1 && abs(arrow.bounds.maxX - 220) < 0.1)
    #expect(abs(arrow.bounds.minY - 66) < 0.1 && abs(arrow.bounds.maxY - 94) < 0.1)
    for (distance, wanted) in [
      (50, 2.6), (100, 3.6), (150, 4.6), (175, 12.2), (180, 9.9), (190, 5.2),
    ] as [(CGFloat, CGFloat)] {
      #expect(abs(try halfWidth(at: distance, of: arrow) - wanted) < 0.15, "at \(distance)")
    }
  }

  @Test("The shaft of a straight arrow is equally thick, and a double arrow has two equal heads")
  func otherForms() async throws {
    let straight = try arrow(in: await open(.straight))
    for distance in [10, 100, 165] as [CGFloat] {
      #expect(abs(try halfWidth(at: distance, of: straight) - 5) < 0.15)
    }
    #expect(abs(straight.bounds.minX - 20) < 0.1)

    let double = try arrow(in: await open(.double))
    #expect(abs(double.bounds.minX - 20) < 0.1 && abs(double.bounds.maxX - 220) < 0.1)
    #expect(abs(try halfWidth(at: 100, of: double) - 5) < 0.15)
    for distance in [10, 20, 25] as [CGFloat] {
      let (one, other) = (
        try halfWidth(at: distance, of: double), try halfWidth(at: 200 - distance, of: double)
      )
      #expect(abs(one - other) < 0.05)
      #expect(one > 5)
    }
  }

  @Test("A short arrow is a small arrow, not only a head")
  func short() async throws {
    let arrow = try arrow(in: await open(to: CGPoint(x: 50, y: 80)))
    #expect(abs(arrow.bounds.height - 14) < 0.1)
    #expect(try halfWidth(at: 5, of: arrow) < 2)
  }

  @Test("An arrow of 30 pixels keeps its shaft at every size")
  func shortAtEverySize() async throws {
    let editor = try await cropt.edit(width: 260, height: 160)
    editor.chooseTool(withKey: "a")
    let sizes = try #require(editor.styleControls.sizes).options.map(\.value)
    #expect(sizes.count == 5)
    for size in sizes {
      let editor = try await open(to: CGPoint(x: 50, y: 80))
      editor.restyle { $0.thickness = size }
      let arrow = try arrow(in: editor)
      let head = arrow.bounds.height / 2
      #expect(try halfWidth(at: 10, of: arrow) < head / 2, "\(size) pixels")
    }
  }

  // MARK: Bending

  @Test("The middle handle bends an arrow, and makes it straight near the middle")
  func bend() async throws {
    let editor = try await open()
    let straight = editor.content
    #expect(
      editor.annotationPart(at: CGPoint(x: 120, y: 80), tolerance: 2) == .handle(.middle))

    editor.drag(from: CGPoint(x: 120, y: 80), to: CGPoint(x: 120, y: 120))
    let bent = editor.content
    #expect(try arrow(in: editor).contains(CGPoint(x: 120, y: 120), tolerance: 0))
    #expect(try !arrow(in: editor).contains(CGPoint(x: 120, y: 80), tolerance: 0))
    #expect(editor.content.annotations.count == 1)

    editor.drag(from: CGPoint(x: 120, y: 120), to: CGPoint(x: 120.9, y: 80.4))
    #expect(editor.content == straight)

    editor.undo()
    #expect(editor.content == bent)
    editor.undo()
    #expect(editor.content == straight)
  }

  @Test("The bend turns and grows with the ends, in one step to undo")
  func bendFollows() async throws {
    let editor = try await open(to: CGPoint(x: 120, y: 80))
    editor.drag(from: CGPoint(x: 70, y: 80), to: CGPoint(x: 70, y: 60))
    let bent = editor.content

    // Now it points down, and is half as long.
    editor.drag(from: CGPoint(x: 120, y: 80), to: CGPoint(x: 20, y: 130))

    let middle = try #require(arrow(in: editor).handles.first { $0.kind == .middle }).position
    #expect(abs(middle.x - 30) < 0.01 && abs(middle.y - 105) < 0.01)
    editor.undo()
    #expect(editor.content == bent)
  }

  @Test("A short arrow has no handle in the middle, so it can still be moved")
  func shortHasNoMiddle() async throws {
    let editor = try await open(to: CGPoint(x: 30, y: 80))
    #expect(try arrow(in: editor).handles(tolerance: 7).count == 2)
    editor.choose(.select)
    #expect(editor.annotationPart(at: CGPoint(x: 25, y: 80), tolerance: 7) == .body)
  }

  // MARK: Sizes

  @Test(
    "Marks are as large as the image needs",
    arguments: [
      (360, 160, 2, 7), (1900, 1100, 2, 14), (3456, 2000, 2, 20), (1900, 1100, 1, 10),
      (1000, 64_000, 2, 13),
    ] as [(CGFloat, CGFloat, CGFloat, CGFloat)])
  func sizes(width: CGFloat, height: CGFloat, scale: CGFloat, thickness: CGFloat) async throws {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    screen.images[1] = try KnownImage.make(
      width: Int(width), height: Int(height), filledWith: white, in: space)
    let size = CGSize(width: width / scale, height: height / scale)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: scale))
    let editor = try await cropt.editNewestThumbnail()

    editor.chooseTool(withKey: "a")

    #expect(editor.style.thickness == thickness)
    #expect(editor.style.leastOutline == scale / 2)
    let sizes = try #require(editor.styleControls.sizes).options
    #expect(sizes.map(\.value) == sizes.map(\.value).sorted())
    #expect(sizes.first { $0.title == "Medium" }?.value == thickness)
  }

  @Test("Each kind keeps its own size, and arrows and shapes share the colour")
  func ownSizes() async throws {
    let editor = try await cropt.edit(width: 260, height: 160)
    editor.chooseTool(withKey: "a")
    editor.restyle {
      $0.thickness = 9
      $0.color = .black
    }
    editor.chooseTool(withKey: "r")
    #expect(editor.style.thickness < 9)
    #expect(editor.style.color == .black)
    editor.chooseTool(withKey: "a")
    #expect(editor.style.thickness == 9)
  }

  // MARK: Outline and shadow

  @Test("The outline and the shadow stay inside the bounds", arguments: ["tapered", "bent"])
  func insideBounds(shape: String) async throws {
    let editor = try await open(from: CGPoint(x: 60, y: 60), to: CGPoint(x: 180, y: 90))
    editor.restyle { $0.leastOutline = 0.5 }
    if shape == "bent" {
      editor.drag(from: CGPoint(x: 120, y: 75), to: CGPoint(x: 110, y: 100))
    }
    let bounds = try arrow(in: editor).bounds
    let white = KnownImage.Pixel(red: 255, green: 255, blue: 255)

    let rows = try await cropt.exportedRows(of: editor)

    var changed = CGRect.null
    for (row, pixels) in rows.enumerated() {
      for (column, pixel) in pixels.enumerated() where pixel != white {
        changed = changed.union(CGRect(x: column, y: row, width: 1, height: 1))
      }
    }
    // At its edge the shadow must already have faded out, or it would be cut there.
    #expect(bounds.insetBy(dx: 0.5, dy: 0.5).contains(changed))
    #expect(changed.maxY > 98, "There is a shadow below it")
  }

  @Test("The window shows the shadow as the Export, at any zoom", arguments: [0.5, 1, 3])
  func zoom(zoom: CGFloat) async throws {
    let editor = try await open(.straight)
    editor.restyle {
      $0.thickness = 24
      $0.leastOutline = 0.5
    }
    let export = try await cropt.exportedRows(of: editor)

    let window = try KnownImage.rows(of: editor.windowImage(zoom: zoom))

    for y in stride(from: 40, to: 130, by: 2) {
      let shown = Int(window[Int((CGFloat(y) + 0.5) * zoom)][Int(100 * zoom)].green)
      // A sharp edge lies between two pixels, so the neighbours count too.
      let near = (y - 2...y + 2).map { Int(export[$0][100].green) }
      let (low, high) = (near.min() ?? 0, near.max() ?? 0)
      #expect((low - 4...high + 4).contains(shown), "row \(y)")
    }
  }

  @Test("Yellow and white get a dark outline, and other colours a white one")
  func outlineColor() async throws {
    for (name, color) in AnnotationColor.palette {
      let editor = try await open(.straight)
      editor.restyle {
        $0.thickness = 20
        $0.color = color
        $0.leastOutline = 3
      }
      let pixels = try await cropt.exportedRows(of: editor)
      // Its lower edge is at 90.
      let edge = pixels[91][100].green
      #expect((edge < 60) == ["Yellow", "White"].contains(name), "\(name)")
      #expect(edge < 60 || edge == 255, "\(name)")
    }
  }

  @Test(
    "Every colour has an outline and a shadow on light, dark and red",
    arguments: [(255, 255, 255), (28, 29, 36), (255, 59, 48)] as [(CGFloat, CGFloat, CGFloat)])
  func outlineAndShadow(red: CGFloat, green: CGFloat, blue: CGFloat) async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let color = CGColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
    screen.images[1] = try KnownImage.make(width: 260, height: 160, filledWith: color, in: space)
    for (name, color) in AnnotationColor.palette {
      let editor = try await open(.straight)
      editor.restyle {
        $0.thickness = 20
        $0.color = color
        $0.leastOutline = 3
      }
      let pixels = try await cropt.exportedRows(of: editor).map { $0[100] }
      let (inside, outline, background) = (pixels[80], pixels[91], pixels[20])
      #expect(outline != inside, "\(name) has an outline")
      let isLight = !["Yellow", "White"].contains(name)
      #expect(isLight ? outline.green == 255 : outline.green < 60, "\(name) has an outline")
      #expect(pixels[94...100].contains { $0 != background }, "\(name) has a shadow")
    }
  }

  @Test("The setting changes only new marks")
  func setting() async throws {
    let first = try await cropt.edit(width: 260, height: 160)
    first.chooseTool(withKey: "a")
    first.drag(from: CGPoint(x: 20, y: 80), to: CGPoint(x: 220, y: 80))

    cropt.controller.settings[.outlinesMarks] = false
    let second = try await cropt.edit(width: 260, height: 160)
    second.chooseTool(withKey: "a")
    second.drag(from: CGPoint(x: 20, y: 80), to: CGPoint(x: 220, y: 80))

    #expect(try arrow(in: first).style.leastOutline != nil)
    #expect(try arrow(in: second).style.leastOutline == nil)
  }
}
