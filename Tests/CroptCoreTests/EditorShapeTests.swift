import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Draws each shape as the user does and reads the pixels of the Export.
@MainActor
@Suite("Arrows, lines, rectangles and ellipses")
struct EditorShapeTests {
  private let black = KnownImage.Pixel(red: 0, green: 0, blue: 0)

  /// An Editor on an image of 100 x 60 pixels, where red is the column and green is the row.
  private func open() async throws -> (cropt: InMemoryCropt, editor: Editor) {
    try await open(KnownImage.make(width: 100, height: 60, blue: 90))
  }

  private func open(_ image: CGImage) async throws -> (cropt: InMemoryCropt, editor: Editor) {
    let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
    let size = CGSize(width: image.width, height: image.height)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))
    return (cropt, try await cropt.editNewestThumbnail())
  }

  private func original(_ column: Int, _ row: Int) -> KnownImage.Pixel {
    KnownImage.Pixel(red: UInt8(column), green: UInt8(row), blue: 90)
  }

  private func export(
    _ made: (cropt: InMemoryCropt, editor: Editor)
  ) async throws -> [[KnownImage.Pixel]] {
    await made.cropt.controller.perform(.copy, in: made.editor)
    return try KnownImage.rows(of: KnownImage.decode(try #require(made.cropt.clipboard.png)))
  }

  /// Draws with the tool that has `key`, in black.
  private func draw(
    _ key: String, in editor: Editor, from start: CGPoint, to end: CGPoint,
    thickness: CGFloat = 4, filled: Bool = false
  ) {
    #expect(editor.chooseTool(withKey: key))
    editor.restyle {
      $0.color = .black
      $0.thickness = thickness
      $0.leastOutline = nil
      $0[.fill] = filled ? .filled : .outlined
    }
    editor.drag(from: start, to: end)
  }

  /// Checks that `box` is black and that everything around it is as it was.
  private func expectOnly(_ box: CGRect, isHiddenIn rows: [[KnownImage.Pixel]]) throws {
    for row in 0..<60 {
      for column in 0..<100 {
        let isInside = box.contains(CGPoint(x: column, y: row))
        try #require(
          rows[row][column] == (isInside ? black : original(column, row)), "\(column), \(row)")
      }
    }
  }

  // MARK: Rectangles that hide something

  @Test("A filled rectangle hides every pixel in it, edges included, and none around it")
  func filledRectangle() async throws {
    let made = try await open()
    draw(
      "r", in: made.editor, from: CGPoint(x: 40.3, y: 30.2), to: CGPoint(x: 10.4, y: 10.6),
      filled: true)
    try await expectOnly(
      CGRect(x: 10, y: 11, width: 30, height: 19), isHiddenIn: export(made))
  }

  @Test("A filled rectangle still hides everything after it was moved and resized")
  func filledRectangleAfterChanges() async throws {
    let made = try await open()
    draw(
      "r", in: made.editor, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 30, y: 30), filled: true)
    made.editor.choose(.select)
    made.editor.drag(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 30.4, y: 24.7))
    made.editor.drag(from: CGPoint(x: 40, y: 35), to: CGPoint(x: 60.6, y: 40.3))
    try await expectOnly(
      CGRect(x: 20, y: 15, width: 41, height: 25), isHiddenIn: export(made))
  }

  @Test("A filled rectangle is opaque on a transparent image too")
  func filledRectangleOnTransparency() async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let clear = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)
    let made = try await open(KnownImage.make(width: 30, height: 30, filledWith: clear, in: space))
    draw(
      "r", in: made.editor, from: CGPoint(x: 5, y: 5), to: CGPoint(x: 20, y: 20), filled: true)
    await made.cropt.controller.perform(.copy, in: made.editor)

    let alphas = try KnownImage.alphas(
      of: KnownImage.decode(try #require(made.cropt.clipboard.png)))

    #expect(alphas[5...19].allSatisfy { $0[5...19].allSatisfy { $0 == 255 } })
    #expect(alphas[4][10] == 0)
    #expect(alphas[10][20] == 0)
  }

  @Test(
    "Outline and shadow lie only around lines, never around a filled shape", arguments: ["r", "e"])
  func outlineOnlyAroundLines(key: String) async throws {
    let box = CGRect(x: 30, y: 15, width: 40, height: 30)
    for filled in [true, false] {
      let made = try await open()
      made.editor.chooseTool(withKey: key)
      made.editor.restyle {
        $0.thickness = 6
        $0[.fill] = filled ? .filled : .outlined
      }
      #expect(made.editor.style.leastOutline != nil)
      made.editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
      let rows = try await export(made)
      #expect((rows[46][50] == original(50, 46)) == filled, "Just below it")
      #expect((made.editor.content.annotations.first?.bounds == box) == filled)
    }
  }

  @Test("A line, a pencil stroke and an outlined shape look the same in the window and the Export")
  func outlinesInTheWindow() async throws {
    let made = try await open()
    for key in ["l", "p", "r", "e", "n"] {
      made.editor.chooseTool(withKey: key)
      made.editor.restyle { $0.thickness = key == "n" ? 30 : 5 }
      made.editor.drag(from: CGPoint(x: 25, y: 20), to: CGPoint(x: 70, y: 40))
      let shown = try KnownImage.rows(of: made.editor.windowImage())
      #expect(try await export(made) == shown)

      // Nothing is cut at the edge of its bounds.
      let bounds = try #require(made.editor.content.annotations.first).bounds
      var changed = CGRect.null
      for row in 0..<60 {
        for column in 0..<100 where shown[row][column] != original(column, row) {
          changed = changed.union(CGRect(x: column, y: row, width: 1, height: 1))
        }
      }
      #expect(bounds.insetBy(dx: 0.5, dy: 0.5).contains(changed), "\(key)")
      made.editor.undo()
    }
  }

  // MARK: Each shape

  @Test("An outlined rectangle is as thick as chosen, and what is in it stays visible")
  func outlinedRectangle() async throws {
    let made = try await open()
    draw("r", in: made.editor, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 50, y: 40))

    let rows = try await export(made)

    #expect(rows[10][10] == original(10, 10), "The corner is round")
    #expect(rows[25][10...13].allSatisfy { $0 == black })
    #expect(rows[25][46...49].allSatisfy { $0 == black })
    #expect(rows[13][30] == black)
    #expect(rows[14][30] == original(30, 14))
    #expect(rows[25][14] == original(14, 25))
    #expect(rows[25][9] == original(9, 25))
    #expect(rows[25][50] == original(50, 25))
  }

  @Test(
    "An ellipse touches the middle of each side and leaves the corners",
    arguments: [false, true])
  func ellipse(filled: Bool) async throws {
    let made = try await open()
    draw(
      "e", in: made.editor, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 70, y: 50),
      filled: filled)

    let rows = try await export(made)

    #expect(rows[30][12] == black)
    #expect(rows[30][67] == black)
    #expect(rows[12][40] == black)
    #expect(rows[47][40] == black)
    #expect(rows[11][11] == original(11, 11))
    #expect(rows[48][68] == original(68, 48))
    #expect(rows[30][40] == (filled ? black : original(40, 30)))
  }

  @Test("A line joins both ends of the drag")
  func line() async throws {
    let made = try await open()
    draw("l", in: made.editor, from: CGPoint(x: 10, y: 20), to: CGPoint(x: 50, y: 20))

    let rows = try await export(made)

    #expect(rows[18...21].allSatisfy { $0[10..<50].allSatisfy { $0 == black } })
    #expect(rows[17][30] == original(30, 17))
    #expect(rows[22][30] == original(30, 22))
    #expect(rows[20][53] == original(53, 20))
  }

  @Test("A slanted line follows the drag")
  func slantedLine() async throws {
    let made = try await open()
    draw("l", in: made.editor, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 50, y: 50))
    let rows = try await export(made)
    #expect(rows[30][30] == black)
    #expect(rows[30][40] == original(40, 30))
  }

  @Test("An arrow points at the end of the drag, with a head wider than its line")
  func arrow() async throws {
    let made = try await open()
    draw("a", in: made.editor, from: CGPoint(x: 80, y: 30), to: CGPoint(x: 20, y: 30))

    let rows = try await export(made)
    func height(at column: Int) -> Int {
      rows.indices.count { rows[$0][column] == black }
    }

    #expect(rows[30][19] == original(19, 30), "Nothing goes past the point")
    #expect(rows[30][20] != original(20, 30), "The point is where the drag ended")
    #expect(height(at: 40) >= 2)
    #expect(height(at: 30) > 6)
    #expect(height(at: 24) < height(at: 30), "The head gets narrower towards the point")
  }

  @Test("A tiny arrow and an outline thicker than its box stay in their place")
  func tiny() async throws {
    let made = try await open()
    draw(
      "a", in: made.editor, from: CGPoint(x: 20, y: 20), to: CGPoint(x: 24, y: 20), thickness: 24)
    draw(
      "r", in: made.editor, from: CGPoint(x: 60, y: 20), to: CGPoint(x: 70, y: 30), thickness: 24)

    let rows = try await export(made)

    #expect(rows[20][18] == original(18, 20))
    #expect(rows[20][26] == original(26, 20))
    #expect(rows[25][61] == black)
    #expect(rows[25][59] == original(59, 25))
    #expect(rows[25][70] == original(70, 25))
  }

  @Test("Shapes stay on the same part of the image after the crop changes")
  func crop() async throws {
    let made = try await open()
    draw(
      "r", in: made.editor, from: CGPoint(x: 30, y: 20), to: CGPoint(x: 50, y: 40), filled: true)
    made.editor.choose(.crop)
    made.editor.drag(from: CGPoint(x: 25, y: 15), to: CGPoint(x: 90, y: 55))
    made.editor.choose(.select)

    var rows = try await export(made)
    #expect(rows[4][10] == original(35, 19))
    #expect(rows[5][5] == black)
    #expect(rows[24][24] == black)
    #expect(rows[25][10] == original(35, 40))

    // It can still be changed, and it is still whole when the crop goes away.
    made.editor.drag(from: CGPoint(x: 40, y: 30), to: CGPoint(x: 26, y: 30))
    made.editor.resetCrop()
    rows = try await export(made)
    try expectOnly(CGRect(x: 16, y: 20, width: 20, height: 20), isHiddenIn: rows)
  }

  @Test("A click with a drawing tool draws nothing")
  func click() async throws {
    let made = try await open()
    draw("r", in: made.editor, from: CGPoint(x: 30, y: 20), to: CGPoint(x: 31, y: 21))
    #expect(made.editor.content.annotations.isEmpty)
    #expect(!made.editor.canUndo)
  }
}
