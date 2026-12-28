import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Cropping, undo and redo")
struct EditorCropTests {
  private let cropt: InMemoryCropt
  private static let whole = CGRect(x: 0, y: 0, width: 100, height: 50)

  init() throws {
    cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)]))
  }

  /// An Editor on an image of 100 x 50 pixels, with the crop tool chosen.
  private func cropEditor() async throws -> Editor {
    await cropt.capture(Self.whole)
    let editor = try await cropt.editNewestThumbnail()
    editor.choose(.crop)
    return editor
  }

  @Test("The Export has only the pixels inside the crop")
  func export() async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 30, y: 20), to: CGPoint(x: 70, y: 30))
    #expect(editor.content.crop == CGRect(x: 30, y: 20, width: 40, height: 10))

    await cropt.controller.perform(.copy, in: editor)

    let rows = try KnownImage.rows(of: KnownImage.decode(try #require(cropt.clipboard.png)))
    #expect(rows.count == 10)
    #expect(rows.first?.count == 40)
    #expect(rows.first?.first == KnownImage.Pixel(red: 30, green: 20, blue: 0))
    #expect(rows.last?.last == KnownImage.Pixel(red: 69, green: 29, blue: 0))
  }

  @Test("A crop can be made larger again while the Editor is open")
  func enlarge() async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 30, y: 20), to: CGPoint(x: 70, y: 30))
    editor.choose(.select)
    editor.choose(.crop)

    editor.drag(from: CGPoint(x: 30, y: 20), to: CGPoint(x: 10, y: 5))

    #expect(editor.content.crop == CGRect(x: 10, y: 5, width: 60, height: 25))
  }

  @Test("The crop tool shows the whole image, and the others only the crop")
  func shownArea() async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 30, y: 20), to: CGPoint(x: 70, y: 30))
    #expect(editor.shownArea == Self.whole)

    editor.choose(.select)

    #expect(editor.shownArea == CGRect(x: 30, y: 20, width: 40, height: 10))
  }

  @Test(
    "Each edge and corner moves by itself",
    arguments: [
      (CGPoint(x: 20, y: 10), CGRect(x: 25, y: 13, width: 55, height: 27)),
      (CGPoint(x: 80, y: 10), CGRect(x: 20, y: 13, width: 65, height: 27)),
      (CGPoint(x: 80, y: 40), CGRect(x: 20, y: 10, width: 65, height: 33)),
      (CGPoint(x: 20, y: 40), CGRect(x: 25, y: 10, width: 55, height: 33)),
      (CGPoint(x: 50, y: 10), CGRect(x: 20, y: 13, width: 60, height: 27)),
      (CGPoint(x: 50, y: 40), CGRect(x: 20, y: 10, width: 60, height: 33)),
      (CGPoint(x: 20, y: 25), CGRect(x: 25, y: 10, width: 55, height: 30)),
      (CGPoint(x: 80, y: 25), CGRect(x: 20, y: 10, width: 65, height: 30)),
      // Inside, the whole crop moves.
      (CGPoint(x: 50, y: 25), CGRect(x: 25, y: 13, width: 60, height: 30)),
    ])
  func handles(from start: CGPoint, expected: CGRect) async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 20, y: 10), to: CGPoint(x: 80, y: 40))

    editor.drag(from: start, to: CGPoint(x: start.x + 5, y: start.y + 3))

    #expect(editor.content.crop == expected)
  }

  @Test("A drag outside the image stops at its edges, and the crop keeps its size when moved")
  func staysInside() async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 60, y: 30), to: CGPoint(x: 500, y: 500))
    #expect(editor.content.crop == CGRect(x: 60, y: 30, width: 40, height: 20))

    editor.drag(from: CGPoint(x: 80, y: 40), to: CGPoint(x: -500, y: -500))

    #expect(editor.content.crop == CGRect(x: 0, y: 0, width: 40, height: 20))
  }

  @Test("A crop always keeps at least one pixel, and always covers whole pixels")
  func wholePixels() async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 10.4, y: 10.6), to: CGPoint(x: 30.3, y: 20.2))
    #expect(editor.content.crop == CGRect(x: 10, y: 11, width: 20, height: 9))

    editor.drag(from: CGPoint(x: 30, y: 15), to: CGPoint(x: 10, y: 15))

    #expect(editor.content.crop.width == 1)
  }

  @Test("A click outside the crop changes nothing")
  func click() async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 20, y: 10), to: CGPoint(x: 60, y: 40))

    editor.drag(from: CGPoint(x: 90, y: 45), to: CGPoint(x: 91, y: 45))

    #expect(editor.content.crop == CGRect(x: 20, y: 10, width: 40, height: 30))
  }

  // MARK: Fixed proportions

  @Test("Choosing a ratio changes the crop at once, and every drag keeps it")
  func fixedRatio() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.square)
    #expect(editor.content.crop == CGRect(x: 25, y: 0, width: 50, height: 50))

    // A corner keeps the opposite corner where it is.
    editor.drag(from: CGPoint(x: 75, y: 50), to: CGPoint(x: 55, y: 45))
    #expect(editor.content.crop == CGRect(x: 25, y: 0, width: 45, height: 45))

    // An edge keeps the opposite edge, and the crop grows evenly to both sides of it.
    editor.drag(from: CGPoint(x: 47, y: 45), to: CGPoint(x: 47, y: 21))
    #expect(editor.content.crop == CGRect(x: 37, y: 0, width: 21, height: 21))

    // A new crop has the ratio too.
    editor.drag(from: CGPoint(x: 90, y: 40), to: CGPoint(x: 70, y: 38))
    #expect(editor.content.crop == CGRect(x: 70, y: 20, width: 20, height: 20))
  }

  @Test("A fixed crop never leaves the image")
  func fixedRatioAtTheEdge() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.wide)

    editor.drag(from: CGPoint(x: 50, y: 25), to: CGPoint(x: 0, y: 0))
    let crop = editor.content.crop
    editor.drag(from: CGPoint(x: crop.maxX, y: crop.maxY), to: CGPoint(x: 900, y: 900))

    let largest = editor.content.crop
    #expect(Self.whole.contains(largest))
    #expect(largest.height == 50)
    #expect(largest.width == 89, "50 × 16 / 9 is 88.9")
  }

  @Test("A fixed crop at an edge of the image can still grow from every side")
  func fixedRatioGrowsAtTheEdge() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.square)
    editor.drag(from: CGPoint(x: 0, y: 10), to: CGPoint(x: 20, y: 30))
    #expect(editor.content.crop == CGRect(x: 0, y: 10, width: 20, height: 20))

    editor.drag(from: CGPoint(x: 10, y: 30), to: CGPoint(x: 10, y: 40))

    #expect(editor.content.crop == CGRect(x: 0, y: 10, width: 30, height: 30))
  }

  @Test("Trying one ratio after another does not make the crop smaller and smaller")
  func ratiosDoNotShrink() async throws {
    let editor = try await cropEditor()
    editor.drag(from: CGPoint(x: 40, y: 15), to: CGPoint(x: 60, y: 35))

    for _ in 0..<10 {
      editor.chooseCropRatio(.wide)
      editor.chooseCropRatio(.tall)
      editor.chooseCropRatio(.square)
    }

    #expect(abs(editor.content.crop.width - 20) <= 2)
    #expect(editor.content.crop.width == editor.content.crop.height)
  }

  @Test("Original keeps the proportions of the Capture")
  func originalRatio() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.original)
    #expect(editor.content.crop == Self.whole)

    editor.drag(from: CGPoint(x: 100, y: 50), to: CGPoint(x: 60, y: 30))

    #expect(editor.content.crop == CGRect(x: 0, y: 0, width: 60, height: 30))
  }

  @Test("A click on a handle changes nothing, whatever the ratio")
  func clickOnHandle() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.wide)
    let before = editor.content
    let crop = before.crop
    editor.drag(from: CGPoint(x: crop.minX, y: 25), to: CGPoint(x: crop.minX, y: 25))
    #expect(editor.content == before)
  }

  // MARK: Undo and redo

  @Test("Undo and redo go through every change, one drag at a time")
  func undoAndRedo() async throws {
    let editor = try await cropEditor()
    #expect(!editor.canUndo)
    #expect(editor.press(at: CGPoint(x: 10, y: 10), tolerance: 2))
    editor.drag(to: CGPoint(x: 40, y: 30))
    editor.drag(to: CGPoint(x: 50, y: 40))
    editor.release()
    let first = editor.content
    editor.chooseCropRatio(.square)
    let second = editor.content
    #expect(!editor.canRedo)

    editor.undo()
    #expect(editor.content == first)
    editor.undo()
    #expect(editor.content.crop == Self.whole)
    #expect(!editor.canUndo)
    editor.undo()
    #expect(editor.content.crop == Self.whole)

    editor.redo()
    #expect(editor.content == first)
    editor.redo()
    #expect(editor.content == second)
    #expect(!editor.canRedo)
  }

  @Test("A new change after undo clears what could be redone")
  func changeAfterUndo() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.square)
    editor.undo()

    editor.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 40, y: 30))

    #expect(!editor.canRedo)
  }

  @Test("The Export follows undo and redo")
  func exportAfterUndo() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.square)
    editor.applyCrop()
    editor.undo()
    await cropt.controller.perform(.copy, in: editor)
    #expect(try KnownImage.decode(try #require(cropt.clipboard.png)).width == 100)

    editor.redo()
    await cropt.controller.perform(.copy, in: editor)

    #expect(try KnownImage.decode(try #require(cropt.clipboard.png)).width == 50)
  }

  @Test("Cancelling a drag, or undoing during it, puts the crop back")
  func cancelDrag() async throws {
    let editor = try await cropEditor()
    #expect(editor.press(at: CGPoint(x: 10, y: 10), tolerance: 2))
    editor.drag(to: CGPoint(x: 40, y: 30))
    editor.stepBack()
    editor.drag(to: CGPoint(x: 45, y: 35))
    editor.release()
    #expect(editor.content.crop == Self.whole)
    #expect(!editor.canUndo)

    editor.chooseCropRatio(.square)
    #expect(editor.press(at: CGPoint(x: 75, y: 50), tolerance: 2))
    editor.drag(to: CGPoint(x: 40, y: 30))
    editor.undo()
    editor.release()

    #expect(editor.content.crop == CGRect(x: 25, y: 0, width: 50, height: 50))
    #expect(!editor.canRedo)
  }

  @Test("Reset gives the whole image back, and can be undone")
  func reset() async throws {
    let editor = try await cropEditor()
    editor.chooseCropRatio(.square)

    editor.resetCrop()
    #expect(editor.content.crop == Self.whole)
    #expect(editor.content.cropRatio == .free)

    editor.undo()
    #expect(editor.content.crop.width == 50)
  }

  // MARK: Tools

  @Test("Each tool has its own key, and other keys do nothing")
  func toolKeys() async throws {
    let editor = try await cropEditor()
    #expect(Set(EditorTool.all.map(\.key)).count == EditorTool.all.count)
    editor.chooseTool(withKey: "v")
    #expect(editor.tool == .select)
    #expect(editor.chooseTool(withKey: "C"))
    #expect(editor.tool == .crop)
    #expect(!editor.chooseTool(withKey: "§"))
    #expect(editor.tool == .crop)
  }

  @Test("The select tool takes hold of nothing on an empty image, so the view can pan")
  func selectNothing() async throws {
    let editor = try await cropEditor()
    editor.choose(.select)
    #expect(!editor.press(at: CGPoint(x: 50, y: 25), tolerance: 2))
  }
}
