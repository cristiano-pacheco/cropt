import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Places Spotlights as the user does and reads the pixels of the Export.
@MainActor
@Suite("Spotlights")
struct EditorSpotlightTests {
  private let black = KnownImage.Pixel(red: 0, green: 0, blue: 0)
  private let first = CGRect(x: 10, y: 10, width: 30, height: 20)
  private let second = CGRect(x: 30, y: 20, width: 40, height: 30)
  private let cropt: InMemoryCropt

  /// An image of 100 x 60 pixels, where red is the column and green is the row.
  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 60, blue: 200)]))
  }

  private func open() async throws -> Editor {
    try await cropt.edit(width: 100, height: 60)
  }

  /// Draws from the top left to the bottom right corner of `box`, and leaves nothing selected.
  private func draw(_ key: String, _ box: CGRect, in editor: Editor) {
    #expect(editor.chooseTool(withKey: key))
    editor.restyle {
      $0.color = .black
      $0[.fill] = .filled
    }
    editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
    editor.choose(.select)
    editor.stepBack()
  }

  private func original(_ column: Int, _ row: Int) -> KnownImage.Pixel {
    KnownImage.Pixel(red: UInt8(column), green: UInt8(row), blue: 200)
  }

  /// Checks that exactly `areas` are as they were, and that the rest is dark, everywhere the same.
  private func expectOnly(
    _ areas: [CGRect], areClearIn editor: Editor, _ comment: Comment? = nil
  ) async throws {
    let rows = try await cropt.exportedRows(of: editor)
    for row in 0..<60 {
      for column in 0..<100 {
        let point = CGPoint(x: column, y: row)
        if areas.contains(where: { $0.contains(point) }) {
          try #require(rows[row][column] == original(column, row), comment)
        } else {
          // 40% of the light is left.
          let pixel = rows[row][column]
          try #require(abs(Int(pixel.blue) - 80) <= 1, comment)
          try #require(abs(Double(pixel.red) - 0.4 * Double(column)) <= 1, comment)
        }
      }
    }
  }

  // MARK: One darkening

  @Test("A Spotlight keeps its area as it was and darkens everything else")
  func one() async throws {
    let editor = try await open()
    draw("s", first, in: editor)
    try await expectOnly([first], areClearIn: editor)
  }

  @Test("Every Spotlight stays clear, also where they overlap, and the rest gets no darker")
  func several() async throws {
    let editor = try await open()
    let third = CGRect(x: 80, y: 5, width: 10, height: 50)
    draw("s", first, in: editor)
    draw("s", second, in: editor)
    draw("s", third, in: editor)
    try await expectOnly([first, second, third], areClearIn: editor)
    editor.undo()
    try await expectOnly([first, second], areClearIn: editor)
  }

  @Test("Deleting any of them leaves the others, and the last one takes the darkness along")
  func delete() async throws {
    let editor = try await open()
    draw("s", first, in: editor)
    draw("s", second, in: editor)

    editor.drag(from: CGPoint(x: 15, y: 15), to: CGPoint(x: 15, y: 15))
    editor.deleteSelection()
    try await expectOnly([second], areClearIn: editor)

    editor.drag(from: CGPoint(x: 60, y: 40), to: CGPoint(x: 60, y: 40))
    editor.deleteSelection()
    #expect(try await cropt.exportedRows(of: editor)[0][99] == original(99, 0))

    editor.undo()
    editor.undo()
    try await expectOnly([first, second], areClearIn: editor)
  }

  @Test("A Spotlight can be moved and resized, each in one step to undo")
  func change() async throws {
    let editor = try await open()
    draw("s", first, in: editor)

    editor.drag(from: CGPoint(x: 25, y: 20), to: CGPoint(x: 45, y: 25))
    let moved = first.offsetBy(dx: 20, dy: 5)
    try await expectOnly([moved], areClearIn: editor)

    editor.drag(from: CGPoint(x: 60, y: 35), to: CGPoint(x: 90, y: 50))
    let resized = CGRect(x: 30, y: 15, width: 60, height: 35)
    try await expectOnly([resized], areClearIn: editor)

    editor.undo()
    try await expectOnly([moved], areClearIn: editor)
    editor.undo()
    try await expectOnly([first], areClearIn: editor)
    editor.redo()
    try await expectOnly([moved], areClearIn: editor)
  }

  @Test("A Spotlight lights the same part of the image after a crop")
  func crop() async throws {
    let editor = try await open()
    draw("s", first, in: editor)
    editor.choose(.crop)
    editor.drag(from: CGPoint(x: 20, y: 5), to: CGPoint(x: 90, y: 55))
    editor.choose(.select)

    let rows = try await cropt.exportedRows(of: editor)
    #expect(rows[5][0] == original(20, 10))
    #expect(rows[24][19] == original(39, 29))
    #expect(rows[24][20].blue == 80)
    #expect(rows[4][0].blue == 80)

    editor.resetCrop()
    try await expectOnly([first], areClearIn: editor)
  }

  @Test("Outside the image, a drag places no Spotlight, which would only darken")
  func outside() async throws {
    let editor = try await open()
    editor.chooseTool(withKey: "s")
    editor.drag(from: CGPoint(x: 100, y: 10), to: CGPoint(x: 120, y: 50))
    #expect(editor.content.annotations.isEmpty)
    #expect(!editor.canUndo)
  }

  // MARK: With other Annotations

  @Test("What was there before the first Spotlight is darkened with the image, what came later not")
  func order() async throws {
    let editor = try await open()
    let white = try #require(AnnotationColor.palette.first { $0.name == "White" }).color
    func drawWhite(at x: CGFloat) {
      editor.chooseTool(withKey: "r")
      editor.restyle {
        $0.color = white
        $0[.fill] = .filled
      }
      editor.drag(from: CGPoint(x: x, y: 40), to: CGPoint(x: x + 8, y: 50))
    }
    drawWhite(at: 5)
    draw("s", first, in: editor)
    drawWhite(at: 20)
    // A second Spotlight must not darken what already stands out.
    draw("s", CGRect(x: 60, y: 5, width: 30, height: 20), in: editor)

    let row = try await cropt.exportedRows(of: editor)[45]

    #expect(row[8] == KnownImage.Pixel(red: 102, green: 102, blue: 102))
    #expect(row[24] == KnownImage.Pixel(red: 255, green: 255, blue: 255))
  }

  @Test("Without the lowest Spotlight, the darkness lies where the next one is")
  func deleteLowest() async throws {
    let editor = try await open()
    draw("s", first, in: editor)
    editor.change {
      $0.annotations.append(StampAnnotation(bounds: CGRect(x: 80, y: 40, width: 10, height: 10)))
    }
    draw("s", second, in: editor)
    #expect(try await cropt.exportedRows(of: editor)[45][85].red == 255)

    editor.drag(from: CGPoint(x: 15, y: 15), to: CGPoint(x: 15, y: 15))
    editor.deleteSelection()

    #expect(try await cropt.exportedRows(of: editor)[45][85].red == 102)
    editor.undo()
    #expect(try await cropt.exportedRows(of: editor)[45][85].red == 255)
  }

  @Test(
    "What was hidden stays hidden in a Spotlight, whichever came first", arguments: ["rs", "sr"])
  func hidden(order: String) async throws {
    let editor = try await open()
    let hidden = CGRect(x: 20, y: 5, width: 10, height: 20)
    for key in order { draw(String(key), key == "r" ? hidden : first, in: editor) }

    let rows = try await cropt.exportedRows(of: editor)

    #expect(rows[5..<25].allSatisfy { $0[20..<30].allSatisfy { $0 == black } })
    #expect(rows[15][15] == original(15, 15))
  }

  @Test("A Redaction in and out of a Spotlight stays hidden too", arguments: ["bs", "sb"])
  func redaction(order: String) async throws {
    let editor = try await open()
    let hidden = CGRect(x: 20, y: 5, width: 10, height: 20)
    for key in order { draw(String(key), key == "b" ? hidden : first, in: editor) }

    let rows = try await cropt.exportedRows(of: editor)

    // In the image, no two pixels beside each other are equal. In one tile, all are.
    for row in rows[5..<25] {
      #expect(row[24..<30].allSatisfy { $0 == row[24] })
      #expect(row[20..<24].allSatisfy { $0 == row[20] })
    }
    #expect(rows[15][15] == original(15, 15))
    #expect(rows[25][25] == original(25, 25))
  }

  @Test("What reads the image beneath it sees the darkness of the Spotlights below and above")
  func readers() async throws {
    let editor = try await open()
    draw("s", first, in: editor)
    // As a Redaction does. It mirrors its rows.
    editor.change {
      $0.annotations.append(MirrorAnnotation(bounds: CGRect(x: 32, y: 0, width: 4, height: 60)))
    }
    draw("s", second, in: editor)

    let rows = try await cropt.exportedRows(of: editor)

    #expect(rows[34][33] == original(33, 25), "Clear in both")
    #expect(rows[19][33] == original(33, 40), "Clear only in the one above")
    #expect(rows[57][33].blue == 80, "Clear in none")
  }

  @Test("A click in a Spotlight takes what lies in it first, and else the Spotlight")
  func clickThrough() async throws {
    let editor = try await open()
    draw("r", CGRect(x: 15, y: 15, width: 8, height: 8), in: editor)
    draw("s", first, in: editor)
    let ids = editor.content.annotations.map(\.id)

    editor.drag(from: CGPoint(x: 19, y: 19), to: CGPoint(x: 19, y: 19))
    #expect(editor.selectedAnnotation?.id == ids[0])
    editor.drag(from: CGPoint(x: 32, y: 25), to: CGPoint(x: 32, y: 25))
    #expect(editor.selectedAnnotation?.id == ids[1])
    #expect(editor.annotationPart(at: CGPoint(x: 80, y: 50), tolerance: 2) == nil, "In the dark")
  }
}
