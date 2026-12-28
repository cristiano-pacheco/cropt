import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Draws by hand as the user does and reads the pixels of the Export.
@MainActor
@Suite("The pencil")
struct EditorPencilTests {
  private let black = KnownImage.Pixel(red: 0, green: 0, blue: 0)
  private let cropt: InMemoryCropt

  /// An image of 100 x 60 pixels, where red is the column and green is the row.
  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 60, blue: 90)]))
  }

  /// An Editor with a black pencil of 4 pixels.
  private func open() async throws -> Editor {
    let editor = try await cropt.edit(width: 100, height: 60)
    #expect(editor.chooseTool(withKey: "p"))
    editor.restyle {
      $0.color = .black
      $0.thickness = 4
      $0.leastOutline = nil
    }
    return editor
  }

  private func original(_ column: Int, _ row: Int) -> KnownImage.Pixel {
    KnownImage.Pixel(red: UInt8(column), green: UInt8(row), blue: 90)
  }

  @Test("The pencil follows the pointer, and turns its corners into curves")
  func smooth() async throws {
    let editor = try await open()
    editor.drag(along: [
      CGPoint(x: 10, y: 10), CGPoint(x: 50, y: 10), CGPoint(x: 50, y: 50),
    ])

    let rows = try await cropt.exportedRows(of: editor)

    #expect(rows[10][15] == black)
    #expect(rows[45][50] == black)
    #expect(rows[15][45] == black, "The curve")
    #expect(rows[10][49] == original(49, 10), "The corner itself")
    #expect(rows[30][30] == original(30, 30), "It does not go straight to the end")
  }

  @Test("A long stroke is whole, and one step to undo")
  func longStroke() async throws {
    let editor = try await open()
    let wave = (0...800).map { step in
      CGPoint(x: 10 + CGFloat(step) / 10, y: 30 + 15 * sin(CGFloat(step) / 40))
    }
    editor.drag(along: wave)

    let rows = try await cropt.exportedRows(of: editor)

    for point in wave.dropFirst(20).dropLast(20) {
      try #require(rows[Int(point.y)][Int(point.x)] == black, "\(point)")
    }
    editor.undo()
    #expect(editor.content.annotations.isEmpty)
    #expect(!editor.canUndo)
  }

  @Test("The edge of a long stroke is even all along")
  func evenEdge() async throws {
    let editor = try await open()
    // Half a pixel off, so the pixels along the edge are only partly covered.
    editor.drag(along: (0...800).map { CGPoint(x: 10 + CGFloat($0) / 10, y: 30.5) })
    let rows = try await cropt.exportedRows(of: editor)
    let edge = rows[28][15...85].map(\.green)
    #expect(edge.allSatisfy { $0 == edge.first && $0 > 0 && $0 < 28 })
  }

  @Test("A click draws nothing")
  func click() async throws {
    let editor = try await open()
    editor.drag(from: CGPoint(x: 30, y: 20), to: CGPoint(x: 30.4, y: 20))
    #expect(editor.content.annotations.isEmpty)
    #expect(!editor.canUndo)
  }

  @Test("The next stroke can start anywhere on the last one, which keeps its colour")
  func nextStroke() async throws {
    let editor = try await open()
    editor.drag(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 60, y: 40))
    let first = try #require(editor.content.annotations.first)

    editor.restyle { $0.color = .red }
    editor.drag(from: CGPoint(x: 60, y: 40), to: CGPoint(x: 80, y: 20))

    #expect(editor.content.annotations.count == 2)
    #expect((editor.content.annotations[0].style.color, first.style.color) == (.black, .black))
    #expect(editor.content.annotations[0].bounds == first.bounds)
    #expect(editor.content.annotations[1].style.color == .red)
  }

  @Test("A stroke is found along its curve, not inside it")
  func hitTesting() async throws {
    let editor = try await open()
    editor.drag(along: [
      CGPoint(x: 10, y: 10), CGPoint(x: 50, y: 10), CGPoint(x: 50, y: 50),
    ])
    editor.choose(.select)
    #expect(editor.annotationPart(at: CGPoint(x: 45, y: 15), tolerance: 1) == .body)
    #expect(editor.annotationPart(at: CGPoint(x: 25, y: 35), tolerance: 1) == nil)
  }

  @Test("A straight stroke can be made longer and stays straight")
  func resizeStraightStroke() async throws {
    let editor = try await open()
    editor.drag(from: CGPoint(x: 20, y: 30), to: CGPoint(x: 40, y: 30))
    editor.choose(.select)
    editor.drag(from: CGPoint(x: 30, y: 30), to: CGPoint(x: 30, y: 30))

    editor.drag(from: CGPoint(x: 40, y: 30), to: CGPoint(x: 80, y: 45))

    let rows = try await cropt.exportedRows(of: editor)
    #expect(rows[30][20...79].allSatisfy { $0 == black })
    #expect(rows[33][50] == original(50, 33))
  }
}
