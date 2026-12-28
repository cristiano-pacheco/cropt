import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Crop snapping")
struct CropSnappingTests {
  /// An Editor that crops an image of 600 x 400 pixels, one for each point. `brightness` gives each
  /// of them.
  private func editor(
    width: Int = 600, height: Int = 400, _ brightness: (Int, Int) -> UInt8 = { _, _ in 230 }
  ) async throws -> Editor {
    var bytes = Data(capacity: width * height * 4)
    for y in 0..<height {
      for x in 0..<width {
        let value = brightness(x, y)
        bytes.append(contentsOf: [value, value, value, 255])
      }
    }
    let image = try KnownImage.make(width: width, height: height, bytes: NSData(data: bytes))
    let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
    await cropt.capture(CGRect(x: 0, y: 0, width: width, height: height))
    let editor = try await cropt.editNewestThumbnail()
    editor.choose(.crop)
    return editor
  }

  /// A panel with straight edges at x 210 and 450, y 90 and 260, and letters in it.
  nonisolated private static func panel(_ x: Int, _ y: Int) -> UInt8 {
    guard (210..<450).contains(x), (90..<260).contains(y) else { return 250 }
    let isLetter = (130..<142).contains(y) && x % 7 < 3 && (230..<300).contains(x)
    return isLetter ? 20 : 225
  }

  /// Presses at the first point and holds the crop at the second. Returns where it is and snapped.
  private func hold(
    _ start: (CGFloat, CGFloat), _ end: (CGFloat, CGFloat), in editor: Editor,
    with modifiers: DragModifiers = []
  ) -> (crop: CGRect, snap: CropSnap) {
    _ = editor.press(
      at: CGPoint(x: start.0, y: start.1), tolerance: Editor.pointerTolerance)
    editor.drag(to: CGPoint(x: end.0, y: end.1), with: modifiers)
    defer { editor.release() }
    return (editor.content.crop, editor.cropSnap)
  }

  @Test("Dragged edges snap to the edges of the image and to its middle")
  func imageEdges() async throws {
    let editor = try await editor()
    let corner = hold((100, 100), (595, 396), in: editor)
    #expect(corner.crop == CGRect(x: 100, y: 100, width: 500, height: 300))
    #expect(corner.snap.x == 600)
    #expect(corner.snap.y == 400)
    #expect(editor.cropSnap.x == nil, "the line goes with the drag")

    let middle = hold((600, 250), (305, 250), in: editor)
    #expect(middle.crop.maxX == 300)
    #expect(middle.snap.x == 300)
    #expect(middle.snap.y == nil)
    #expect(hold((300, 250), (307, 250), in: editor).crop.maxX == 307, "it is too far")
  }

  @Test("Dragged edges snap to a panel, but not to its letters")
  func panel() async throws {
    let editor = try await editor(Self.panel)
    let drawn = hold((150, 50), (455, 264), in: editor)
    #expect(drawn.crop == CGRect(x: 150, y: 50, width: 300, height: 210))
    #expect(drawn.snap.x == 450)
    #expect(drawn.snap.y == 260)

    let resized = hold((150, 50), (205, 94), in: editor)
    #expect(resized.crop == CGRect(x: 210, y: 90, width: 240, height: 170))

    // Among the letters.
    #expect(hold((210, 170), (260, 170), in: editor).crop.minX == 260)
  }

  @Test("⌘ turns snapping off during the drag")
  func command() async throws {
    let editor = try await editor(Self.panel)
    let free = hold((150, 50), (455, 264), in: editor, with: .command)
    #expect(free.crop == CGRect(x: 150, y: 50, width: 305, height: 214))
    #expect(free.snap == editor.cropSnap)
  }

  @Test("Nothing snaps to a gradient or to noise")
  func noEdges() async throws {
    var random = SystemRandomNumberGenerator()
    let noise = try await editor { _, _ in UInt8.random(in: 0...255, using: &random) }
    let smooth = try await editor { x, y in UInt8((x + y) * 255 / 1000) }
    // 14 for each pixel, so every column differs enough from the one before.
    let steep = try await editor { x, _ in UInt8(min(max((x - 100) * 14, 0), 250)) }
    for editor in [noise, smooth, steep] {
      for x in stride(from: 100, through: 118, by: 3) as StrideThrough<CGFloat> {
        editor.resetCrop()
        let crop = hold((500, 350), (x + 5, x), in: editor).crop
        #expect(crop == CGRect(x: x + 5, y: x, width: 495 - x, height: 350 - x))
      }
    }
  }

  @Test("With a ratio, the ratio holds and one edge snaps")
  func ratio() async throws {
    let editor = try await editor(Self.panel)
    editor.chooseCropRatio(.wide)
    let wide = hold((130, 100), (447, 200), in: editor)
    #expect(wide.crop == CGRect(x: 130, y: 100, width: 320, height: 180))
    #expect(wide.snap.x == 450)
    #expect(wide.snap.y == nil)

    let edge = hold((290, 280), (290, 263), in: editor)
    #expect(edge.crop.maxY == 260)
    #expect(edge.crop.height == 160)
    #expect(edge.crop.width == 284)
  }

  @Test("A moved crop snaps to the image only, and keeps its size")
  func move() async throws {
    let editor = try await editor(Self.panel)
    _ = hold((100, 100), (220, 180), in: editor, with: .command)
    let left = hold((160, 140), (65, 140), in: editor)
    #expect(left.crop == CGRect(x: 0, y: 100, width: 120, height: 80))
    #expect(left.snap.x == 0)
    let panel = hold((60, 140), (148, 140), in: editor)
    #expect(panel.crop.maxX == 208, "an edge of the panel is 2 pixels away")
    let middle = hold((148, 140), (303, 198), in: editor)
    #expect(middle.crop == CGRect(x: 240, y: 160, width: 120, height: 80))
    #expect(middle.snap.x == 300)
    #expect(middle.snap.y == 200)
  }

  @Test(
    "A step of a drag is quick, also on huge images",
    arguments: [(3456, 2000, 3), (1000, 64_000, 1)] as [(Int, Int, CGFloat)])
  func speed(width: Int, height: Int, pixelsPerPoint pixels: CGFloat) async throws {
    let bytes = NSData(data: Data(repeating: 200, count: width * height * 4))
    let image = try KnownImage.make(width: width, height: height, bytes: bytes)
    let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
    await cropt.capture(CGRect(x: 0, y: 0, width: width, height: height))
    let editor = try await cropt.editNewestThumbnail()
    editor.choose(.crop)
    #expect(editor.press(at: CGPoint(x: 5, y: 5), tolerance: Editor.pointerTolerance * pixels))
    let clock = ContinuousClock()
    let times = (0..<20).map { step in
      clock.measure {
        editor.drag(
          to: CGPoint(
            x: CGFloat(width) * 0.8 + CGFloat(step), y: CGFloat(height) * 0.8 + CGFloat(step)))
      }
    }
    // An optimised build needs less than 4 ms. This one is not, and other tests run beside it.
    #expect(try #require(times.min()) < .milliseconds(60))
  }
}
