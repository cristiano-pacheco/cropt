import CoreGraphics
import CroptCore
import Testing

@Suite("Where Pins go and how they are resized")
struct PinLayoutTests {
  private let area = CGRect(x: 1000, y: 100, width: 800, height: 600)
  /// A Pin of 200x100 points, twice as wide as it is high.
  private var layout: PinLayout {
    PinLayout(sizeOnScreen: CGSize(width: 200, height: 100), in: area)
  }
  private let start = CGRect(x: 1300, y: 350, width: 200, height: 100)

  // MARK: Where a Pin appears

  @Test("A Pin appears in the middle of the display at its size on screen")
  func middle() {
    #expect(layout.firstFrame(avoiding: []) == CGRect(x: 1300, y: 350, width: 200, height: 100))
  }

  @Test("A Pin larger than the display is made smaller without distortion")
  func tooLarge() {
    let layout = PinLayout(sizeOnScreen: CGSize(width: 1600, height: 400), in: area)

    #expect(layout.firstFrame(avoiding: []) == CGRect(x: 1000, y: 300, width: 800, height: 200))
  }

  @Test("New Pins do not hide the ones already there")
  func cascade() {
    var frames: [CGRect] = []
    for _ in 0..<5 { frames.append(layout.firstFrame(avoiding: frames)) }

    #expect(Set(frames.map(\.minX)).count == 5)
    #expect(frames.allSatisfy { area.contains($0) })
  }

  @Test("A second Pin as large as the display does not hide the first one")
  func largeCascade() {
    let layout = PinLayout(sizeOnScreen: area.size, in: area)
    let first = layout.firstFrame(avoiding: [])
    let second = layout.firstFrame(avoiding: [first])

    #expect(first == area)
    #expect(second == CGRect(x: 1024, y: 76, width: 800, height: 600))
  }

  @Test("With no free place left, the top left corner of a Pin is still on the display")
  func full() {
    var frames: [CGRect] = []
    for _ in 0..<100 { frames.append(layout.firstFrame(avoiding: frames)) }

    #expect(frames.allSatisfy { area.contains(CGPoint(x: $0.minX, y: $0.maxY - 1)) })
  }

  // MARK: Resizing

  @Test(
    "Dragging a corner keeps the proportions and the opposite corner",
    arguments: [
      (PinHandle.topRight, CGVector(dx: 100, dy: 50), CGPoint(x: 1300, y: 350)),
      (.topLeft, CGVector(dx: -100, dy: 50), CGPoint(x: 1200, y: 350)),
      (.bottomRight, CGVector(dx: 100, dy: -50), CGPoint(x: 1300, y: 300)),
      (.bottomLeft, CGVector(dx: -100, dy: -50), CGPoint(x: 1200, y: 300)),
    ])
  func corners(handle: PinHandle, offset: CGVector, origin: CGPoint) {
    #expect(
      layout.frame(dragging: handle, of: start, by: offset)
        == CGRect(origin: origin, size: CGSize(width: 300, height: 150)))
  }

  @Test("Dragging an edge keeps the proportions and the middle of the opposite edge")
  func edges() {
    #expect(
      layout.frame(dragging: .right, of: start, by: CGVector(dx: 100, dy: 999))
        == CGRect(x: 1300, y: 325, width: 300, height: 150))
    #expect(
      layout.frame(dragging: .bottom, of: start, by: CGVector(dx: 999, dy: 50))
        == CGRect(x: 1350, y: 400, width: 100, height: 50))
  }

  @Test("A crooked drag still keeps the proportions")
  func crooked() {
    let frame = layout.frame(dragging: .topRight, of: start, by: CGVector(dx: 90, dy: -20))

    #expect(abs(frame.width / frame.height - 2) < 0.0001)
    #expect(frame.width > start.width)
  }

  @Test("A Pin cannot become too small to grab or larger than the display")
  func limits() {
    let smallest = layout.frame(dragging: .right, of: start, by: CGVector(dx: -5000, dy: 0))
    #expect(smallest.size == CGSize(width: 48, height: 24))

    let largest = layout.frame(dragging: .right, of: start, by: CGVector(dx: 5000, dy: 0))
    #expect(largest.size == CGSize(width: 800, height: 400))
  }

  @Test("A tiny Capture is pinned at its own size and can only grow")
  func tiny() {
    let layout = PinLayout(sizeOnScreen: CGSize(width: 10, height: 10), in: area)
    let first = layout.firstFrame(avoiding: [])
    #expect(first.size == CGSize(width: 10, height: 10))

    let smaller = layout.frame(dragging: .right, of: first, by: CGVector(dx: -5, dy: 0))
    #expect(smaller.size == CGSize(width: 10, height: 10))
  }

  // MARK: A Scrolling Capture

  /// A page 5 times as tall as the display, which has 800x600 points free.
  private let page = CGSize(width: 400, height: 3000)
  private var pageLayout: PinLayout { PinLayout(sizeOnScreen: page, in: area) }

  @Test("A tall image opens at its own width and shows only a part")
  func tallImage() {
    #expect(
      pageLayout.firstFrame(avoiding: []) == CGRect(x: 1200, y: 100, width: 400, height: 600))
  }

  @Test("On another display a Pin keeps its size, and gets smaller when it does not fit")
  func otherDisplay() {
    let photo = PinLayout(sizeOnScreen: CGSize(width: 500, height: 400), in: area)
    let moved = { (layout: PinLayout, width: CGFloat, height: CGFloat) in
      layout.firstFrame(keeping: CGSize(width: width, height: height), avoiding: []).size
    }

    #expect(moved(photo, 250, 200) == CGSize(width: 250, height: 200))
    // The whole photo stays visible.
    #expect(moved(photo, 1000, 800) == CGSize(width: 750, height: 600))
    // A page goes on showing a part.
    #expect(moved(pageLayout, 400, 500) == CGSize(width: 400, height: 500))
    #expect(moved(pageLayout, 500, 900) == CGSize(width: 500, height: 600))
  }

  @Test("A tall image that almost fits is shown whole")
  func almostFits() {
    let layout = PinLayout(sizeOnScreen: CGSize(width: 400, height: 640), in: area)

    #expect(layout.firstFrame(avoiding: []).size == CGSize(width: 375, height: 600))
  }

  @Test("A tall image wider than the display opens as wide as the display")
  func tallAndWide() {
    let layout = PinLayout(sizeOnScreen: CGSize(width: 1000, height: 4000), in: area)

    #expect(layout.firstFrame(avoiding: []) == area)
  }

  @Test("A tall image can be enlarged until it is as wide as the display")
  func enlargeTallImage() {
    let first = pageLayout.firstFrame(avoiding: [])

    let larger = pageLayout.frame(dragging: .right, of: first, by: CGVector(dx: 200, dy: 0))
    #expect(larger.size == CGSize(width: 600, height: 600))
    let largest = pageLayout.frame(dragging: .right, of: first, by: CGVector(dx: 5000, dy: 0))
    #expect(largest.size == CGSize(width: 800, height: 600))
  }

  @Test("The top and bottom edges of a tall image change how much of it shows, not its scale")
  func howMuchShows() {
    let first = pageLayout.firstFrame(avoiding: [])

    #expect(
      pageLayout.frame(dragging: .bottom, of: first, by: CGVector(dx: 0, dy: 350))
        == CGRect(x: 1200, y: 450, width: 400, height: 250))
  }

  @Test("A tall image never gets too small for its buttons, however narrow it is")
  func roomForButtons() {
    let narrow = PinLayout(sizeOnScreen: CGSize(width: 40, height: 3000), in: area)
    for layout in [pageLayout, narrow] {
      let first = layout.firstFrame(avoiding: [])
      #expect(PinLayout.hasRoomForButtons(first.size))
      for (handle, offset) in [
        (PinHandle.bottom, CGVector(dx: 0, dy: 5000)), (.right, CGVector(dx: -5000, dy: 0)),
        (.topLeft, CGVector(dx: 5000, dy: -5000)),
      ] {
        let smallest = layout.frame(dragging: handle, of: first, by: offset)
        #expect(PinLayout.hasRoomForButtons(smallest.size))
      }
    }
  }

  @Test("Scrolling moves the part that shows, and stops at both ends")
  func scrolling() {
    // 400x3000 points in a Pin of 200x300: one point of the Pin is 2 points of the image.
    var scroll = PinScroll()
    let image = CGSize(width: 400, height: 3000)
    let window = CGSize(width: 200, height: 300)
    #expect(
      scroll.visiblePart(of: image, in: window) == CGRect(x: 0, y: 0, width: 400, height: 600))

    scroll.move(by: 100, over: image, in: window)
    #expect(
      scroll.visiblePart(of: image, in: window) == CGRect(x: 0, y: 200, width: 400, height: 600))

    scroll.move(by: 9999, over: image, in: window)
    #expect(scroll.visiblePart(of: image, in: window).maxY == 3000)
    scroll.move(by: -9999, over: image, in: window)
    #expect(scroll.visiblePart(of: image, in: window).minY == 0)
  }

  @Test("After resizing, a scrolled Pin still shows the same place")
  func resizeScrolled() {
    var scroll = PinScroll()
    let image = CGSize(width: 400, height: 3000)
    scroll.move(by: 500, over: image, in: CGSize(width: 400, height: 600))

    let part = scroll.visiblePart(of: image, in: CGSize(width: 800, height: 600))
    #expect(part == CGRect(x: 0, y: 500, width: 400, height: 300))
  }

  @Test("An image that fits shows all of it and does not scroll")
  func nothingToScroll() {
    var scroll = PinScroll()
    let image = CGSize(width: 200, height: 100)
    scroll.move(by: 50, over: image, in: CGSize(width: 100, height: 50))

    #expect(
      scroll.visiblePart(of: image, in: CGSize(width: 100, height: 50))
        == CGRect(origin: .zero, size: image))
  }

  // MARK: Handles

  @Test("The edges and corners resize, and the inside moves the Pin")
  func handles() {
    let size = CGSize(width: 200, height: 100)
    #expect(PinHandle(at: CGPoint(x: 199, y: 99), in: size) == .topRight)
    #expect(PinHandle(at: CGPoint(x: 1, y: 1), in: size) == .bottomLeft)
    #expect(PinHandle(at: CGPoint(x: 1, y: 50), in: size) == .left)
    #expect(PinHandle(at: CGPoint(x: 100, y: 99), in: size) == .top)
    #expect(PinHandle(at: CGPoint(x: 100, y: 50), in: size) == nil)
  }

  @Test("The inside of a tiny Pin can still be grabbed")
  func tinyHandles() {
    #expect(PinHandle(at: CGPoint(x: 5, y: 5), in: CGSize(width: 10, height: 10)) == nil)
  }
}
