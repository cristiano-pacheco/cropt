import CoreGraphics
import CroptCore
import Testing

@Suite("Scrolling Capture controls layout")
struct ScrollingControlsLayoutTests {
  private let layout = ScrollingControlsLayout()
  private let visible = CGRect(x: 1920, y: -100, width: 1440, height: 800)

  @Test("The panel is beside the area when there is room on either side")
  func beside() {
    let left = CGRect(x: 2000, y: 100, width: 500, height: 400)
    let right = CGRect(x: 2800, y: 100, width: 500, height: 400)

    #expect(layout.panelFrame(beside: left, in: visible).minX > left.maxX)
    #expect(layout.panelFrame(beside: right, in: visible).maxX < right.minX)
  }

  @Test(
    "The panel is always completely visible",
    arguments: [
      CGRect(x: 1920, y: -100, width: 1440, height: 800),
      CGRect(x: 1920, y: -100, width: 50, height: 20),
      CGRect(x: 3300, y: 680, width: 60, height: 20),
      CGRect(x: 2100, y: -100, width: 1100, height: 30),
    ])
  func visible(area: CGRect) {
    #expect(visible.contains(layout.panelFrame(beside: area, in: visible)))
  }
}
