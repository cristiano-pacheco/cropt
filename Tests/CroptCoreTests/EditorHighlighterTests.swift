import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Highlights as the user does and reads the pixels of the Export.
@MainActor
@Suite("The highlighter")
struct EditorHighlighterTests {
  /// Text and what is behind it, as levels of grey.
  struct Text: Sendable {
    let ink: UInt8
    let paper: UInt8
    /// The blue of the paper, when it is not grey.
    var paperBlue: UInt8?
    var wanted = 4.5
  }

  /// An Editor with the highlighter, on an image of 90 x 60 pixels with vertical bars of `text`: 10
  /// pixels of paper, 10 of ink and so on.
  private func open(_ text: Text) async throws -> (cropt: InMemoryCropt, editor: Editor) {
    var bytes = Data()
    for _ in 0..<60 {
      for column in 0..<90 {
        let level = column / 10 % 2 == 0 ? text.paper : text.ink
        let isPaper = column / 10 % 2 == 0
        bytes.append(contentsOf: [level, level, isPaper ? text.paperBlue ?? level : level, 255])
      }
    }
    let image = try KnownImage.make(width: 90, height: 60, bytes: NSData(data: bytes))
    let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
    let editor = try await cropt.edit(width: 90, height: 60)
    #expect(editor.chooseTool(withKey: "h"))
    return (cropt, editor)
  }

  /// How well two colours can be told apart, from 1 to 21, as WCAG 2 defines it. It asks for at
  /// least 4.5 for text.
  private func contrast(_ one: KnownImage.Pixel, _ other: KnownImage.Pixel) -> Double {
    func light(_ pixel: KnownImage.Pixel) -> Double {
      func linear(_ level: UInt8) -> Double {
        let value = Double(level) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * linear(pixel.red) + 0.7152 * linear(pixel.green)
        + 0.0722 * linear(pixel.blue)
    }
    let (first, second) = (light(one), light(other))
    return (max(first, second) + 0.05) / (min(first, second) + 0.05)
  }

  @Test(
    "Text stays legible under every colour, dark on light and light on dark",
    arguments: [Text(ink: 0, paper: 255), Text(ink: 255, paper: 0)],
    AnnotationColor.palette.map(\.color))
  func legible(text: Text, color: AnnotationColor) async throws {
    let made = try await open(text)
    made.editor.restyle { $0.color = color }
    made.editor.drag(from: CGPoint(x: 5, y: 30), to: CGPoint(x: 85, y: 30))

    let row = try await made.cropt.exportedRows(of: made.editor)[30]

    #expect(contrast(row[45], row[55]) >= 4.5)
    #expect((row[45].green > row[55].green) == (text.paper > text.ink), "It is not inverted")
  }

  @Test(
    "Grey text stays legible too",
    arguments: [
      Text(ink: 0x59, paper: 255), Text(ink: 0xE0, paper: 0x1D, paperBlue: 0x24),
      // Dim text on dark gives way a little, so that the mark can be seen at all.
      Text(ink: 0xAA, paper: 0x1E, wanted: 3),
    ],
    AnnotationColor.palette.map(\.color))
  func legibleGrey(text: Text, color: AnnotationColor) async throws {
    let made = try await open(text)
    made.editor.restyle { $0.color = color }
    made.editor.drag(from: CGPoint(x: 5, y: 30), to: CGPoint(x: 85, y: 30))

    let row = try await made.cropt.exportedRows(of: made.editor)[30]

    // Black can only take light away, so it costs light text more than the other colours do.
    #expect(contrast(row[45], row[55]) >= (color == .black ? 3 : text.wanted))
  }

  @Test(
    "The mark itself can be seen on light and on dark",
    arguments: [Text(ink: 0x59, paper: 255), Text(ink: 0xAA, paper: 0x1E)])
  func visible(text: Text) async throws {
    let made = try await open(text)
    made.editor.drag(from: CGPoint(x: 5, y: 30), to: CGPoint(x: 85, y: 30))

    let rows = try await made.cropt.exportedRows(of: made.editor)
    let paper = rows[30][45]

    #expect(rows[5][45] == KnownImage.Pixel(red: text.paper, green: text.paper, blue: text.paper))
    #expect(Int(paper.red) - Int(paper.blue) >= 30, "Yellow")
  }

  @Test("A stroke that crosses itself is no darker there")
  func crossing() async throws {
    let made = try await open(Text(ink: 255, paper: 255))
    made.editor.restyle { $0.thickness = 12 }
    // Hundreds of points, back and forth over the same line and then across it.
    let along = (0...160).map { CGPoint(x: 10 + CGFloat($0) / 2, y: 30) }
    let across = (0...80).map { CGPoint(x: 45, y: 10 + CGFloat($0) / 2) }
    made.editor.drag(along: along + along.reversed() + across)

    let rows = try await made.cropt.exportedRows(of: made.editor)

    let mark = rows[30][80]
    #expect(mark.blue < 200)
    #expect(rows[26...33].allSatisfy { $0[12...86].allSatisfy { $0 == mark } })
    #expect(rows[14...45].allSatisfy { $0[41...48].allSatisfy { $0 == mark } })
  }

  @Test("It starts yellow and broad whatever the colour of the shapes, and remembers its own")
  func ownStyle() async throws {
    let made = try await open(Text(ink: 0, paper: 255))
    let editor = made.editor
    let first = editor.style
    #expect(AnnotationColor.palette.first { $0.name == "Yellow" }?.color == first.color)
    editor.chooseTool(withKey: "p")
    #expect(editor.style.color == .red)
    #expect(editor.style.thickness < first.thickness)
    editor.restyle { $0.color = .black }
    editor.chooseTool(withKey: "h")
    #expect(editor.style == first)
  }

  @Test("It can get another colour, in one step to undo")
  func recolor() async throws {
    let made = try await open(Text(ink: 0, paper: 255))
    made.editor.drag(from: CGPoint(x: 5, y: 30), to: CGPoint(x: 85, y: 30))
    let yellow = try await made.cropt.exportedRows(of: made.editor)
    made.editor.choose(.select)
    made.editor.drag(from: CGPoint(x: 45, y: 30), to: CGPoint(x: 45, y: 30))

    let blue = try #require(AnnotationColor.palette.first { $0.name == "Blue" }).color
    made.editor.restyle { $0.color = blue }

    let mark = try await made.cropt.exportedRows(of: made.editor)[30][45]
    #expect(mark.blue > mark.red)
    made.editor.undo()
    #expect(try await made.cropt.exportedRows(of: made.editor) == yellow)
  }
}
