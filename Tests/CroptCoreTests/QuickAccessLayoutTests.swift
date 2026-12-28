import CoreGraphics
import CroptCore
import Testing

@Suite("Quick Access layout")
struct QuickAccessLayoutTests {
  // A display without its menu bar and Dock, which can be on the left or at the bottom: the area
  // starts to the right of and above the origin. It has room for three Thumbnails above each other
  // and four side by side.
  private let area = CGRect(x: 100, y: 50, width: 1000, height: 650)
  private let layout = QuickAccessLayout()

  @Test("Thumbnails start in the bottom left corner and stack upwards")
  func stackUpwards() {
    #expect(
      layout.frames(count: 3, in: area) == [
        CGRect(x: 116, y: 66, width: 216, height: 152),
        CGRect(x: 116, y: 230, width: 216, height: 152),
        CGRect(x: 116, y: 394, width: 216, height: 152),
      ])
  }

  @Test("A new Thumbnail does not move the ones already there")
  func staysInPlace() {
    #expect(layout.frames(count: 4, in: area).dropLast() == layout.frames(count: 3, in: area)[...])
  }

  @Test("A full column continues in a new one beside it")
  func newColumn() {
    let frames = layout.frames(count: 4, in: area)
    #expect(frames.last == CGRect(x: 344, y: 66, width: 216, height: 152))
  }

  @Test("However many there are, every Thumbnail stays on the display")
  func alwaysOnTheDisplay() {
    let frames = layout.frames(count: 40, in: area)
    #expect(frames.count == 40)
    #expect(frames.allSatisfy { area.contains($0) })
  }

  @Test("No Thumbnails need no frames")
  func empty() {
    #expect(layout.frames(count: 0, in: area).isEmpty)
  }

  @Test(
    "From any corner, Thumbnails stack away from it and continue in a column towards the middle",
    arguments: [
      (ScreenCorner.bottomLeft, [CGPoint(x: 116, y: 66), CGPoint(x: 116, y: 230)], 344.0),
      (.bottomRight, [CGPoint(x: 868, y: 66), CGPoint(x: 868, y: 230)], 640),
      (.topLeft, [CGPoint(x: 116, y: 532), CGPoint(x: 116, y: 368)], 344),
      (.topRight, [CGPoint(x: 868, y: 532), CGPoint(x: 868, y: 368)], 640),
    ])
  func corners(corner: ScreenCorner, first: [CGPoint], nextColumn: CGFloat) {
    let frames = QuickAccessLayout(corner: corner).frames(count: 4, in: area)
    #expect(frames.prefix(2).map(\.origin) == first)
    #expect(frames.last?.origin == CGPoint(x: nextColumn, y: first[0].y))
  }

  @Test("Larger Thumbnails take more room, and all stay on the display")
  func sizes() {
    let widths = ThumbnailSize.allCases.map { size in
      let frames = QuickAccessLayout(corner: .topRight, size: size).frames(count: 40, in: area)
      #expect(frames.allSatisfy { area.contains($0) })
      return frames[0].width
    }
    #expect(widths == widths.sorted())
    #expect(Set(widths).count == 3)
  }
}
