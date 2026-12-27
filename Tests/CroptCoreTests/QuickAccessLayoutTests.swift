import CoreGraphics
import CroptCore
import Testing

@Suite("Quick Access layout")
struct QuickAccessLayoutTests {
  // A display without its menu bar and Dock, which can be on the left or at the bottom: the area
  // starts to the right of and above the origin. It has room for three Thumbnails above each other
  // and four side by side.
  private let area = CGRect(x: 100, y: 50, width: 1000, height: 700)
  private let layout = QuickAccessLayout()

  @Test("Thumbnails start in the bottom left corner and stack upwards")
  func stackUpwards() {
    #expect(
      layout.frames(count: 3, in: area) == [
        CGRect(x: 116, y: 66, width: 220, height: 172),
        CGRect(x: 116, y: 250, width: 220, height: 172),
        CGRect(x: 116, y: 434, width: 220, height: 172),
      ])
  }

  @Test("A new Thumbnail does not move the ones already there")
  func staysInPlace() {
    #expect(layout.frames(count: 4, in: area).dropLast() == layout.frames(count: 3, in: area)[...])
  }

  @Test("A full column continues in a new one beside it")
  func newColumn() {
    let frames = layout.frames(count: 4, in: area)
    #expect(frames.last == CGRect(x: 348, y: 66, width: 220, height: 172))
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
}
