import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("The crop session")
struct EditorCropSessionTests {
  private static let whole = CGRect(x: 0, y: 0, width: 600, height: 400)
  private let cropt: InMemoryCropt
  private let editor: Editor

  init() async throws {
    let bytes = NSData(data: Data(repeating: 200, count: 600 * 400 * 4))
    let image = try KnownImage.make(width: 600, height: 400, bytes: bytes)
    cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
    await cropt.capture(Self.whole)
    editor = try await cropt.editNewestThumbnail()
  }

  /// Drags with the pointer that the window has when one point is `1 / zoom` pixels.
  private func drag(
    _ start: (CGFloat, CGFloat), _ end: (CGFloat, CGFloat), zoom: CGFloat = 1,
    with modifiers: DragModifiers = []
  ) {
    let start = CGPoint(x: start.0, y: start.1)
    let end = CGPoint(x: end.0, y: end.1)
    guard editor.press(at: start, tolerance: Editor.pointerTolerance / zoom) else { return }
    editor.drag(to: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), with: modifiers)
    editor.drag(to: end, with: modifiers)
    editor.release()
  }

  /// A session with a crop of 300 x 200 that the user drew.
  private func cropByHand() {
    editor.choose(.crop)
    drag((100, 100), (400, 300))
  }

  // MARK: Drags

  @Test(
    "A first drag from beside a corner or edge gives the drawn area",
    arguments: [
      (6, 6), (300, 6), (594, 6), (594, 200), (594, 394), (300, 394), (6, 394), (6, 200),
    ] as [(CGFloat, CGFloat)], [1, 0.79] as [CGFloat])
  func firstDrag(from start: (CGFloat, CGFloat), zoom: CGFloat) {
    editor.choose(.crop)
    drag(start, (250, 150), zoom: zoom)
    #expect(
      editor.content.crop
        == CGRect(
          x: min(start.0, 250), y: min(start.1, 150), width: abs(start.0 - 250),
          height: abs(start.1 - 150)))
  }

  @Test("The handles outside an untouched crop still resize it")
  func handlesOfTheWholeImage() {
    editor.choose(.crop)
    drag((-15, -15), (45, 25))
    #expect(editor.content.crop == CGRect(x: 60, y: 40, width: 540, height: 360))
  }

  @Test("After choosing a ratio, a drag inside draws a crop with that ratio")
  func drawWithRatio() {
    editor.choose(.crop)
    editor.chooseCropRatio(.wide)
    drag((100, 100), (260, 150))
    #expect(editor.content.crop == CGRect(x: 100, y: 100, width: 160, height: 90))
  }

  @Test("Once drawn, a drag inside moves the crop")
  func move() {
    cropByHand()
    #expect(editor.cropPart(at: CGPoint(x: 200, y: 200), tolerance: 7) == .inside)
    drag((200, 200), (210, 220))
    #expect(editor.content.crop == CGRect(x: 110, y: 120, width: 300, height: 200))
  }

  @Test("A short drag outside changes nothing, and a longer one draws a new crop")
  func outside() {
    cropByHand()
    let before = editor.content
    drag((500, 350), (508, 350))
    #expect(editor.content == before)
    drag((500, 350), (560, 380))
    #expect(editor.content.crop == CGRect(x: 500, y: 350, width: 60, height: 30))
  }

  @Test("A click with a shaky hand in an untouched crop changes nothing")
  func shakyClick() {
    editor.choose(.crop)
    drag((200, 200), (202, 201))
    #expect(editor.content.crop == Self.whole)
  }

  @Test("The whole length of a corner's mark takes hold of the corner")
  func cornerMark() {
    cropByHand()
    #expect(editor.cropPart(at: CGPoint(x: 98, y: 118), tolerance: 7) == .handle(.topLeft))
    #expect(editor.cropPart(at: CGPoint(x: 98, y: 150), tolerance: 7) == .handle(.left))
    #expect(editor.cropPart(at: CGPoint(x: 107, y: 150), tolerance: 7) == .handle(.left))
    #expect(editor.cropPart(at: CGPoint(x: 109, y: 150), tolerance: 7) == .inside)
    #expect(editor.cropPart(at: CGPoint(x: 86, y: 150), tolerance: 7) == .handle(.left))
    #expect(editor.cropPart(at: CGPoint(x: 85, y: 150), tolerance: 7) == .outside)
  }

  @Test("A small crop can still be moved from its middle")
  func smallCrop() {
    editor.choose(.crop)
    drag((100, 100), (112, 112))
    drag((106, 106), (116, 116))
    #expect(editor.content.crop == CGRect(x: 110, y: 110, width: 12, height: 12))
  }

  @Test("⇧ draws a square and keeps the present proportions while resizing")
  func shift() {
    editor.choose(.crop)
    drag((100, 100), (300, 150), with: .shift)
    #expect(editor.content.crop == CGRect(x: 100, y: 100, width: 200, height: 200))

    editor.resetCrop()
    drag((100, 100), (300, 200))
    drag((300, 200), (400, 210), with: .shift)
    #expect(editor.content.crop == CGRect(x: 100, y: 100, width: 300, height: 150))
  }

  // MARK: Ending the session

  @Test("Apply keeps the crop and gives back the tool from before")
  func apply() throws {
    let arrow = try #require(EditorTool.all.first { $0.title == "Arrow" })
    editor.choose(arrow)
    cropByHand()
    editor.applyCrop()
    #expect(!editor.isCropping)
    #expect(editor.tool == arrow)
    #expect(editor.shownArea == CGRect(x: 100, y: 100, width: 300, height: 200))
  }

  @Test("Another tool applies the crop and becomes the tool")
  func anotherTool() {
    cropByHand()
    #expect(editor.chooseTool(withKey: "r"))
    #expect(editor.tool.title == "Rectangle")
    #expect(editor.content.crop.width == 300)
  }

  @Test("Cancel and Escape restore the crop from before the session, without a step to undo")
  func cancel() {
    cropByHand()
    editor.applyCrop()
    let before = editor.content

    editor.choose(.crop)
    drag((250, 200), (200, 150))
    editor.chooseCropRatio(.square)
    editor.cancelCrop()
    #expect(editor.content == before)
    #expect(editor.tool == .select)

    editor.choose(.crop)
    editor.chooseCropRatio(.tall)
    editor.stepBack()
    #expect(editor.content == before)
    editor.undo()
    #expect(editor.content.crop == Self.whole)
    #expect(!editor.canUndo)
  }

  @Test("Escape during a drag cancels only that drag")
  func escapeInDrag() {
    cropByHand()
    let before = editor.content
    #expect(editor.press(at: CGPoint(x: 200, y: 200), tolerance: 7))
    editor.drag(to: CGPoint(x: 260, y: 200))
    editor.stepBack()
    editor.release()
    #expect(editor.content == before)
    #expect(editor.isCropping)
  }

  @Test("A session is one step to undo. Inside it, undo goes through its drags")
  func undo() {
    cropByHand()
    let first = editor.content
    drag((200, 200), (220, 220))
    let second = editor.content
    editor.undo()
    #expect(editor.content == first)
    editor.undo()
    #expect(editor.content.crop == Self.whole)
    #expect(!editor.canUndo)
    #expect(
      editor.cropPart(at: CGPoint(x: 200, y: 200), tolerance: 7) == .outside,
      "it is untouched again")
    editor.redo()
    editor.redo()
    #expect(editor.content == second)

    editor.applyCrop()
    editor.undo()
    #expect(editor.content.crop == Self.whole)
    #expect(!editor.canUndo)
    editor.redo()
    #expect(editor.content == second)
  }

  @Test("A session without a change leaves no step, and keeps what can be redone")
  func unchangedSession() {
    cropByHand()
    editor.applyCrop()
    editor.undo()
    editor.choose(.crop)
    #expect(!editor.canUndo)
    #expect(!editor.canRedo)
    editor.applyCrop()
    #expect(!editor.canUndo)
    #expect(editor.canRedo)
  }

  @Test("Copying ends the session and gives the image with that crop")
  func copy() async throws {
    cropByHand()
    await cropt.controller.perform(.copy, in: editor)
    let image = try KnownImage.decode(try #require(cropt.clipboard.png))
    #expect(image.width == 300)
    #expect(image.height == 200)
    #expect(!editor.isCropping)
  }

  // MARK: Controls

  @Test("Width and height set an exact size around the same centre")
  func exactSize() {
    cropByHand()
    #expect(editor.resizeCrop(toWidth: 200))
    #expect(editor.content.crop == CGRect(x: 150, y: 100, width: 200, height: 200))
    #expect(editor.resizeCrop(toHeight: 100))
    #expect(editor.content.crop == CGRect(x: 150, y: 150, width: 200, height: 100))
    #expect(editor.resizeCrop(toWidth: 600))
    #expect(editor.content.crop == CGRect(x: 0, y: 150, width: 600, height: 100))
    let before = editor.content
    #expect(!editor.resizeCrop(toWidth: 601))
    #expect(!editor.resizeCrop(toHeight: 0))
    #expect(editor.content == before)
  }

  @Test("With a ratio, the other side follows")
  func exactSizeWithRatio() {
    editor.choose(.crop)
    editor.chooseCropRatio(.wide)
    #expect(editor.resizeCrop(toWidth: 320))
    #expect(editor.content.crop.size == CGSize(width: 320, height: 180))
    #expect(editor.resizeCrop(toHeight: 90))
    #expect(editor.content.crop.size == CGSize(width: 160, height: 90))
    #expect(editor.largestCropSize == CGSize(width: 600, height: 338))
    #expect(!editor.resizeCrop(toHeight: 400))
    #expect(editor.cropPart(at: CGPoint(x: 300, y: 200), tolerance: 7) == .inside, "it was typed")
  }

  @Test("Swap turns the ratio")
  func swap() {
    editor.choose(.crop)
    #expect(CropRatio.free.swapped == nil)
    #expect(CropRatio.original.swapped == nil)
    #expect(CropRatio.square.swapped == nil)
    editor.chooseCropRatio(.wide)
    editor.resizeCrop(toWidth: 160)
    editor.swapCropRatio()
    #expect(editor.content.cropRatio == .tall)
    #expect(editor.content.crop.size == CGSize(width: 90, height: 160))
  }

  @Test("Reset makes the crop untouched, so the next drag draws")
  func reset() {
    cropByHand()
    editor.resetCrop()
    editor.chooseCropRatio(.square)
    drag((150, 150), (250, 200))
    #expect(editor.content.crop == CGRect(x: 150, y: 150, width: 100, height: 100))
  }

  @Test("Arrow keys move the crop, or its right and bottom edges")
  func arrowKeys() {
    cropByHand()
    editor.nudgeCrop(by: CGVector(dx: 1, dy: 0), at: 10)
    editor.nudgeCrop(by: CGVector(dx: 0, dy: -10), at: 10.5)
    #expect(editor.content.crop == CGRect(x: 101, y: 90, width: 300, height: 200))
    editor.nudgeCrop(by: CGVector(dx: -1, dy: 0), resizing: true, at: 11)
    editor.nudgeCrop(by: CGVector(dx: 0, dy: 10), resizing: true, at: 11.2)
    #expect(editor.content.crop == CGRect(x: 101, y: 90, width: 299, height: 210))
    editor.undo()
    #expect(editor.content.crop == CGRect(x: 100, y: 100, width: 300, height: 200), "one step")

    editor.nudgeCrop(by: CGVector(dx: 1, dy: 0), at: 12)
    editor.nudgeCrop(by: CGVector(dx: 1, dy: 0), at: 13.5)
    editor.undo()
    #expect(editor.content.crop.minX == 101, "a second later it is another step")
  }

  @Test("Arrow keys stop at the image and at one pixel")
  func arrowKeyLimits() {
    editor.choose(.crop)
    drag((5, 5), (13, 30))
    editor.nudgeCrop(by: CGVector(dx: -10, dy: 0), at: 1)
    #expect(editor.content.crop.minX == 0)
    editor.nudgeCrop(by: CGVector(dx: -10, dy: 0), resizing: true, at: 1)
    #expect(editor.content.crop == CGRect(x: 0, y: 5, width: 1, height: 25))
  }

  // MARK: Annotations outside

  @Test("Nothing outside the crop can be selected or deleted, and it returns with a wider crop")
  func hiddenAnnotations() throws {
    editor.change {
      $0.annotations = [StampAnnotation(bounds: CGRect(x: 405, y: 180, width: 40, height: 40))]
    }
    let mark = try #require(editor.content.annotations.first)
    let inMark = CGPoint(x: mark.bounds.midX, y: mark.bounds.midY)
    #expect(editor.press(at: inMark, tolerance: 7))
    editor.release()
    #expect(editor.selectedAnnotation != nil)

    editor.choose(.crop)
    drag((100, 100), (mark.bounds.minX - 2, 300))
    editor.applyCrop()
    #expect(!editor.press(at: inMark, tolerance: 7))
    #expect(
      !editor.press(at: CGPoint(x: editor.content.crop.maxX - 1, y: inMark.y), tolerance: 7),
      "it is near enough, but not to be seen")
    #expect(editor.annotationPart(at: inMark, tolerance: 7) == nil)
    editor.deleteSelection()
    #expect(editor.content.annotations.count == 1)

    editor.choose(.crop)
    editor.resetCrop()
    editor.applyCrop()
    #expect(editor.press(at: inMark, tolerance: 7))
    editor.release()
    #expect(editor.selectedAnnotation?.id == mark.id)

    // Undo hides the selected one.
    editor.undo()
    #expect(editor.selectedAnnotation == nil)
    editor.deleteSelection()
    #expect(editor.content.annotations.count == 1)
  }
}
