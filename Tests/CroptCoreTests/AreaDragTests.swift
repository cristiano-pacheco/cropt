import CoreGraphics
import CroptCore
import Testing

@Suite("Dragging an area")
struct AreaDragTests {
  private let standard = Display(id: 1, size: CGSize(width: 1920, height: 1080), scale: 1)
  private let retina = Display(id: 2, size: CGSize(width: 1512, height: 982), scale: 2)

  private func drag(on display: Display, from start: CGPoint, to end: CGPoint) -> AreaSelection? {
    var drag = AreaDrag(on: display, from: start)
    drag.move(to: end)
    return drag.selection
  }

  @Test("The area goes from where the drag started to the pointer")
  func followsPointer() throws {
    let selection = try #require(
      drag(on: standard, from: CGPoint(x: 100, y: 50), to: CGPoint(x: 110, y: 55)))

    #expect(selection.rect == CGRect(x: 100, y: 50, width: 10, height: 5))
    #expect(selection.display == standard)
  }

  @Test("Dragging up and to the left gives the same area")
  func anyDirection() {
    let selection = drag(
      on: standard, from: CGPoint(x: 110, y: 55), to: CGPoint(x: 100, y: 50))

    #expect(selection?.rect == CGRect(x: 100, y: 50, width: 10, height: 5))
  }

  @Test("The area lines up with whole pixels")
  func snapsToPixels() {
    let start = CGPoint(x: 10.1, y: 10.1)
    let end = CGPoint(x: 20.4, y: 15.6)

    #expect(
      drag(on: standard, from: start, to: end)?.rect == CGRect(x: 10, y: 10, width: 10, height: 6))
    #expect(
      drag(on: retina, from: start, to: end)?.rect
        == CGRect(x: 10, y: 10, width: 10.5, height: 5.5))
  }

  @Test("Dimensions are the pixels of the final image")
  func dimensions() {
    let start = CGPoint(x: 10, y: 10)
    let end = CGPoint(x: 110, y: 60)

    #expect(drag(on: standard, from: start, to: end)?.dimensions == "100 × 50")
    #expect(drag(on: retina, from: start, to: end)?.dimensions == "200 × 100")
  }

  @Test("The area stops at the edges of its display")
  func staysOnDisplay() {
    let selection = drag(
      on: standard, from: CGPoint(x: 1900, y: 20), to: CGPoint(x: 2500, y: -300))

    #expect(selection?.rect == CGRect(x: 1900, y: 0, width: 20, height: 20))
  }

  @Test("A drag from corner to corner covers the whole display")
  func wholeDisplay() {
    // The pointer stops one point before the right and bottom edges.
    #expect(
      drag(on: standard, from: .zero, to: CGPoint(x: 1919, y: 1079))?.dimensions == "1920 × 1080")
    #expect(
      drag(on: retina, from: .zero, to: CGPoint(x: 1511, y: 981))?.dimensions == "3024 × 1964")
  }

  @Test("A click without a drag selects nothing")
  func click() {
    let point = CGPoint(x: 100.2, y: 50.2)

    #expect(AreaDrag(on: standard, from: point).selection == nil)
    #expect(drag(on: standard, from: point, to: CGPoint(x: 100.4, y: 50.4)) == nil)
  }

  @Test("A drag with no height selects nothing")
  func flatDrag() {
    #expect(drag(on: standard, from: CGPoint(x: 10, y: 50), to: CGPoint(x: 90, y: 50)) == nil)
  }
}
