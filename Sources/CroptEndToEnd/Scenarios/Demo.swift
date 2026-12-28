import AppKit
import ImageIO
import UniformTypeIdentifiers

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// The film in the README. docs/end-to-end.md says how to make it again.
  static let demo = [
    Scenario("Film for the README", showing: .light, onlyByName: true) { user in
      let film = DemoFilm(user)
      let scale = user.mac.screen.scale
      let page = ExampleScreen.light.page

      try await user.chooseFromMenuBar("Capture Area")
      let panel = try await user.selectionPanel()
      user.movePointer(to: user.place(CGPoint(x: 120, y: 90)), in: panel)
      try await film.hold(0.6)
      await film.glide(to: user.place(page.origin), in: panel)
      user.press(at: user.place(page.origin), in: panel)
      await film.drag(to: user.place(CGPoint(x: page.maxX, y: page.maxY)))
      try await film.hold(0.3)

      let thumbnail = try await user.thumbnail()
      try await film.hold(0.8)
      try await film.click("Edit", in: thumbnail)
      let window = try await user.find("the Editor") {
        user.editorWindows.first(where: \.isKeyWindow)
      }
      let editor = try EditorPage(window, user: user)
      try await film.hold(0.8)

      @MainActor func place(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        editor.place(of: CGPoint(x: x * scale, y: y * scale))
      }
      try await film.click("Rectangle", in: window)
      try await film.draw(from: place(690, 86), to: place(926, 172), in: window)
      try await film.click("Arrow", in: window)
      try await film.draw(from: place(540, 366), to: place(732, 182), in: window)
      try await film.click("Text", in: window)
      await film.glide(to: place(376, 379), in: window)
      await user.click(at: place(376, 379), in: window)
      for letter in "Chase this one" {
        await user.type(String(letter))
        film.snap(0.07)
      }
      try await film.hold(0.8)

      try await film.click("Copy", in: window)
      _ = try await user.copiedPicture()
      try await film.hold(2)
      try film.write(as: "demo")
    }
  ]
}

/// What the whole screen looks like while the user works, as a GIF.
@MainActor
private final class DemoFilm {
  /// Twice as wide as the README shows it would be sharper, but slow to load.
  private static let width: CGFloat = 1200
  /// The part of the screen where something happens, in points from the bottom left corner.
  private static let part = CGRect(x: 0, y: 50, width: 1440, height: 1010)

  private let user: User
  /// The example screen, already as small as a frame.
  private var background: CGImage?
  private var frames: [(image: CGImage, seconds: Double)] = []

  init(_ user: User) {
    self.user = user
    guard let screen = user.mac.screen.picture.image, let context = canvas() else { return }
    context.draw(screen, in: QuietMac.screenFrame)
    background = context.makeImage()
  }

  // MARK: What the user does

  /// Waits until every fade is over, and shows the result for `seconds`.
  func hold(_ seconds: Double) async throws {
    try await user.waitUntilBackgroundRests()
    var last = screen()
    for _ in 1...20 {
      try await Task.sleep(for: .milliseconds(40))
      let next = screen()
      defer { last = next }
      if pixels(of: next) == pixels(of: last) { break }
    }
    if let last { frames.append((last, seconds)) }
  }

  func glide(to end: CGPoint, in window: NSWindow) async {
    for point in Self.path(from: QuietMac.pointer, to: end) {
      user.movePointer(to: point, in: window)
      await user.settle()
      snap(0.04)
    }
  }

  /// Moves the pressed pointer to `end`, and lets go.
  func drag(to end: CGPoint) async {
    for point in Self.path(from: QuietMac.pointer, to: end) {
      user.move(to: point)
      await user.settle()
      snap(0.04)
    }
    user.release()
    await user.settle()
  }

  func draw(from start: CGPoint, to end: CGPoint, in window: NSWindow) async throws {
    await glide(to: start, in: window)
    user.press(at: start, in: window)
    await drag(to: end)
    try await hold(0.4)
  }

  func click(_ name: String, in window: NSWindow) async throws {
    // The buttons of a Thumbnail are there only under the pointer.
    if window.title == "Thumbnail" {
      await glide(to: CGPoint(x: window.frame.midX, y: window.frame.midY), in: window)
    }
    let control = try await user.control(name, in: window)
    await glide(to: control.center, in: window)
    try await hold(0.3)
    try await user.click(name, in: window)
  }

  /// Slow at both ends, as a hand moves.
  private static func path(from start: CGPoint, to end: CGPoint) -> [CGPoint] {
    let distance = hypot(end.x - start.x, end.y - start.y)
    let count = max(1, min(12, Int(distance / 45)))
    return (1...count).map {
      let time = CGFloat($0) / CGFloat(count)
      let part = time * time * (3 - 2 * time)
      return CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)
    }
  }

  // MARK: Frames

  func snap(_ seconds: Double) {
    if let image = screen() { frames.append((image, seconds)) }
  }

  private func pixels(of image: CGImage?) -> Data? { image?.dataProvider?.data as Data? }

  /// The example screen, every window of Cropt over it, and the pointer.
  private func screen() -> CGImage? {
    guard let background, let context = canvas() else { return nil }
    context.draw(background, in: Self.part)
    for window in user.windows.reversed() {
      guard let image = user.clearDrawing(of: window) else { continue }
      context.saveGState()
      if window is EditorWindow {
        // macOS adds the shadow and the round corners.
        let shape = unsafe CGPath(
          roundedRect: window.frame, cornerWidth: 16, cornerHeight: 16, transform: nil)
        context.saveGState()
        context.setShadow(
          offset: CGSize(width: 0, height: -10), blur: 30,
          color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35))
        context.addPath(shape)
        context.fillPath()
        context.restoreGState()
        context.addPath(shape)
        context.clip()
      }
      context.draw(image, in: window.frame)
      context.restoreGState()
    }
    drawPointer(in: context)
    return context.makeImage()
  }

  /// An empty frame, with places as on the screen.
  private func canvas() -> CGContext? {
    let zoom = Self.width / Self.part.width
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext.canvas(
        width: Int(Self.width), height: Int(Self.part.height * zoom), in: space,
        layout: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.interpolationQuality = .high
    context.scaleBy(x: zoom, y: zoom)
    context.translateBy(x: -Self.part.minX, y: -Self.part.minY)
    return context
  }

  private func drawPointer(in context: CGContext) {
    let isSelecting = user.windows.contains { $0 is SelectionPanel }
    let cursor = isSelecting ? NSCursor.crosshair : NSCursor.arrow
    // Larger than on a Mac, because the film is smaller than the screen.
    let zoom: CGFloat = 1.6
    let size = cursor.image.size
    let box = CGRect(
      x: QuietMac.pointer.x - cursor.hotSpot.x * zoom,
      y: QuietMac.pointer.y - (size.height - cursor.hotSpot.y) * zoom,
      width: size.width * zoom, height: size.height * zoom)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    cursor.image.draw(in: box)
  }

  func write(as name: String) throws {
    let data = NSMutableData()
    guard
      let file = CGImageDestinationCreateWithData(
        data, UTType.gif.identifier as CFString, frames.count, nil)
    else { throw Failure("macOS cannot write a GIF") }
    let forever = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
    CGImageDestinationSetProperties(file, forever as CFDictionary)
    for (image, seconds) in frames {
      let delay = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: seconds]]
      CGImageDestinationAddImage(file, image, delay as CFDictionary)
    }
    guard CGImageDestinationFinalize(file) else { throw Failure("macOS cannot write a GIF") }
    try (data as Data).write(to: Evidence.folder.appending(component: "\(name).gif"))
  }
}
