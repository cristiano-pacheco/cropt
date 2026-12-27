import CoreGraphics
import CroptCore
import Testing

@Suite("Choosing a window")
struct WindowPickerTests {
  /// A standard display, with a Retina display to its left that starts higher up.
  private static let main = PlacedDisplay(
    display: Display(id: 1, size: CGSize(width: 1920, height: 1080), scale: 1), origin: .zero)
  private static let left = PlacedDisplay(
    display: Display(id: 2, size: CGSize(width: 1728, height: 1117), scale: 2),
    origin: CGPoint(x: -1728, y: -37))

  private func window(
    _ id: UInt32, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, layer: Int = 0,
    opacity: Double = 1, isCropt: Bool = false
  ) -> ScreenWindow {
    ScreenWindow(
      id: id, frame: CGRect(x: x, y: y, width: width, height: height), layer: layer,
      opacity: opacity, isCropt: isCropt)
  }

  private func picker(_ windows: ScreenWindow...) -> WindowPicker {
    WindowPicker(windows: windows, displays: [Self.main, Self.left])
  }

  @Test("The window in front is chosen where two overlap")
  func overlap() {
    let picker = picker(window(1, 100, 100, 200, 200), window(2, 200, 200, 400, 400))

    #expect(picker.selection(at: CGPoint(x: 250, y: 250))?.window.id == 1)
    #expect(picker.selection(at: CGPoint(x: 350, y: 350))?.window.id == 2)
    #expect(picker.selection(at: CGPoint(x: 50, y: 50)) == nil)
  }

  @Test("Windows are found on a display to the left of the main one")
  func otherDisplay() {
    let picker = picker(window(1, -1000, -20, 300, 300))

    let selection = picker.selection(at: CGPoint(x: -900, y: -10))

    #expect(selection?.window.id == 1)
    #expect(selection?.display == Self.left.display)
  }

  @Test("A window across two displays belongs to the one that shows most of it")
  func acrossDisplays() {
    let picker = picker(window(1, -100, 100, 400, 300), window(2, -500, 500, 600, 300))

    #expect(picker.selection(at: CGPoint(x: -50, y: 200))?.display == Self.main.display)
    #expect(picker.selection(at: CGPoint(x: 50, y: 600))?.display == Self.left.display)
  }

  @Test("Cropt's own windows and invisible ones do not get in the way")
  func ignoresWhatTheUserDoesNotMean() {
    let picker = picker(
      window(1, 0, 0, 1920, 1080, isCropt: true),
      window(2, 0, 0, 1920, 1080, opacity: 0),
      window(3, 0, 0, 0, 0),
      window(4, 100, 100, 200, 200))

    #expect(picker.selection(at: CGPoint(x: 150, y: 150))?.window.id == 4)
  }

  @Test("The menu bar, the Dock and the wallpaper are not windows, but a floating window is")
  func layers() {
    let picker = picker(
      window(1, 0, 0, 1920, 30, layer: 24),
      // The real Dock covers its whole display.
      window(2, 0, 0, 1920, 1080, layer: 20),
      window(3, 100, 100, 50, 50, layer: 3),
      window(4, 0, 0, 1920, 1080, layer: -2_147_483_603))

    #expect(picker.selection(at: CGPoint(x: 120, y: 120))?.window.id == 3)
    #expect(picker.selection(at: CGPoint(x: 10, y: 10)) == nil)
    #expect(picker.selection(at: CGPoint(x: 900, y: 900)) == nil)
  }
}
