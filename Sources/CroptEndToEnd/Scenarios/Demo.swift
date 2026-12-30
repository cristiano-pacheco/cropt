import AppKit
import ImageIO
import UniformTypeIdentifiers

@testable import CroptApp
@testable import CroptCore

extension Scenario {
  /// The films in the README. docs/end-to-end.md says how to make them again.
  static let demo = [
    // Good news from a screen full of numbers, without the one that is nobody's business.
    Scenario("Film a Capture for the README", showing: .launch, onlyByName: true) { user in
      let film = DemoFilm(user)
      let page = ExampleScreen.launch.page
      QuietMac.pointer = user.place(CGPoint(x: 130, y: 70))
      film.keys = "⌥  ⇧  4"
      try await film.hold(1.2)
      try await user.pressShortcut(KeyCombination(keyCode: 21, modifiers: [.option, .shift]))
      film.keys = nil
      let panel = try await user.selectionPanel()
      try await film.hold(0.3)
      await film.glide(to: user.place(page.origin), in: panel)
      user.press(at: user.place(page.origin), in: panel)
      await film.drag(to: user.place(CGPoint(x: page.maxX, y: page.maxY)))
      let thumbnail = try await user.thumbnail()
      try await film.hold(0.6)
      try await film.click("Edit", in: thumbnail)
      let window = try await user.find("the Editor") {
        user.editorWindows.first(where: \.isKeyWindow)
      }
      let editor = try EditorPage(window, user: user)
      try await film.hold(0.3)
      film.look(at: window)
      try await film.hold(0.4)

      let scale = user.mac.screen.scale
      @MainActor func place(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        editor.place(of: CGPoint(x: x * scale, y: y * scale))
      }
      let revenue = ExampleScreen.revenue
      try await film.click("Redaction", in: window)
      try await film.draw(
        from: place(revenue.minX, revenue.minY), to: place(revenue.maxX, revenue.maxY), in: window)
      try await film.click("Spotlight", in: window)
      for news in [ExampleScreen.newUsers, ExampleScreen.peak] {
        try await film.draw(
          from: place(news.minX, news.minY), to: place(news.maxX, news.maxY), in: window)
      }
      try await film.click("Arrow", in: window)
      try await film.choose("Large", from: "Thickness", in: window)
      try await film.draw(from: place(560, 300), to: place(766, 284), in: window)
      try await film.click("Text", in: window)
      try await film.choose("48 pt", from: "Font size", in: window)
      try await film.choose("White", from: "Colour", in: window)
      try await film.write("Launch day!", at: place(270, 302), in: window)
      try await film.hold(1.2)

      try await film.click("Copy", in: window)
      let copy = try await user.copiedPicture()
      // The Editor closes with the Capture that left.
      try await film.hold(0.8)
      try film.showChat("Skyglow team", "Ten thousand people on day one!", with: copy)
      try await film.hold(3)
      try film.write(as: "capture")
    },

    // From a sketch to an app: a story that no single image can tell.
    Scenario("Film the Board for the README", showing: .prototype, onlyByName: true) { user in
      let scale = user.mac.screen.scale
      _ = try await user.captureArea(ExampleScreen.prototype.page)
      try user.mac.screen.show(.shipped)
      _ = try await user.captureArea(ExampleScreen.shipped.page)
      guard let sketch = ExampleScreen.sketch(scale: scale) else {
        throw Failure("macOS cannot draw the sketch")
      }
      try user.writeImage(sketch, as: "sketch.png", pixelsPerPoint: scale)

      let film = DemoFilm(user)
      QuietMac.pointer = CGPoint(x: 640, y: 120)
      try await film.hold(0.8)
      try await film.click("More", in: user.thumbnails[0], choosing: "Add All to Board")
      let board = try await user.window("Board")
      try await user.wait(for: "2 images on the Board") { board.imagesOnBoard.count == 2 }
      try await film.hold(0.6)
      for thumbnail in user.thumbnails { try await user.click("Close", in: thumbnail) }
      try await user.letTimePass(.seconds(10))
      film.look(at: board)
      user.mac.imageFiles.choice = ["sketch.png"]
      try await film.click("Add Images", in: board)
      try await user.wait(for: "3 images on the Board") { board.imagesOnBoard.count == 3 }
      try await film.hold(0.8)

      // The story starts with the sketch.
      let start = board.imagesOnBoard[2].frame.point(0.5, 0.5)
      await film.glide(to: start, in: board)
      user.press(at: start, in: board)
      await film.drag(to: board.imagesOnBoard[0].frame.point(0.2, 0.5))
      await user.press(.escape)
      try await film.hold(0.8)

      try await film.click("Text", in: board)
      try await film.choose("48 pt", from: "Font size", in: board)
      let first = board.imagesOnBoard[0].frame
      try await film.write(
        "From sketch to App Store in 30 days", at: CGPoint(x: first.minX, y: first.maxY + 36),
        in: board)
      try await film.hold(0.4)
      try await film.click("Arrow", in: board)
      try await film.choose("Extra large", from: "Thickness", in: board)
      for index in 0..<2 {
        let images = board.imagesOnBoard.map(\.frame)
        try await film.draw(
          from: images[index].point(0.8, 0.47), to: images[index + 1].point(0.2, 0.47), in: board)
      }
      try await film.click("Counter", in: board)
      try await film.choose("Extra large", from: "Size", in: board)
      for index in 0..<3 {
        let place = board.imagesOnBoard[index].frame.point(0.12, 0.92)
        await film.glide(to: place, in: board)
        await user.click(at: place, in: board)
        try await film.hold(0.2)
      }
      try await film.hold(1)

      try await film.click("Copy", in: board)
      let copy = try await user.copiedPicture()
      try await film.hold(0.8)
      await user.pressCommand("w")
      try film.showChat("Skyglow team", "Look how far we have come!", with: copy)
      try await film.hold(3.5)
      try film.write(as: "board")
    },
  ]
}

/// What the whole screen looks like while the user works, as a GIF.
@MainActor
private final class DemoFilm {
  private let user: User
  /// The film is as large as the display in points, twice as sharp as the README shows it.
  private let size = QuietMac.screenFrame.size
  private var background: CGImage?
  private var frames: [(image: CGImage, seconds: Double)] = []
  /// The part of the display in the film. It is close while the user works in one window.
  private var view = QuietMac.screenFrame
  /// Keys that the user presses. The film shows them, because nobody could see them.
  var keys: String?

  init(_ user: User) {
    self.user = user
    background = user.mac.screen.picture.image.flatMap(small)
  }

  /// `image` as small as a frame, so each frame is quick to draw.
  private func small(_ image: CGImage) -> CGImage? {
    let context = canvas()
    context?.draw(image, in: CGRect(origin: .zero, size: size))
    return context?.makeImage()
  }

  /// Shows where the image ends up, in place of the app.
  func showChat(_ channel: String, _ message: String, with picture: Picture) throws {
    guard let image = picture.image,
      let chat = ExampleScreen.shipped.chat(
        channel, message, with: image, scale: user.mac.screen.scale)
    else { throw Failure("macOS cannot draw the chat") }
    background = small(chat)
    view = QuietMac.screenFrame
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
    guard let last else { return }
    // Windows come and go in a fade, as on a Mac.
    if let before = frames.last?.image, pixels(of: before) != pixels(of: last) {
      for part in [0.3, 0.7] {
        guard let context = canvas() else { break }
        let whole = CGRect(origin: .zero, size: size)
        context.draw(before, in: whole)
        context.setAlpha(part)
        context.draw(last, in: whole)
        if let image = context.makeImage() { frames.append((image, 0.04)) }
      }
    }
    frames.append((last, seconds))
  }

  /// Goes closer, until `window` fills the film.
  func look(at window: NSWindow) {
    let (start, frame) = (view, window.frame.insetBy(dx: -28, dy: -28))
    let part = min(1, max(frame.width / size.width, frame.height / size.height))
    let end = CGSize(width: size.width * part, height: size.height * part)
    let corner = CGPoint(
      x: min(max(0, frame.midX - end.width / 2), size.width - end.width),
      y: min(max(0, frame.midY - end.height / 2), size.height - end.height))
    for step in 1...10 {
      let time = CGFloat(step) / 10
      let done = time * time * (3 - 2 * time)
      view = CGRect(
        x: start.minX + (corner.x - start.minX) * done,
        y: start.minY + (corner.y - start.minY) * done,
        width: start.width + (end.width - start.width) * done,
        height: start.height + (end.height - start.height) * done)
      snap(0.04)
    }
  }

  /// Changes the style of the tool. The film leaves this out, to stay short.
  func choose(_ choice: String, from slot: String, in window: NSWindow) async throws {
    try await user.click(slot, in: window)
    try await user.click(choice, in: window)
  }

  /// Clicks at `point` and types there.
  func write(_ text: String, at point: CGPoint, in window: NSWindow) async throws {
    await glide(to: point, in: window)
    await user.click(at: point, in: window)
    for letter in text {
      await user.type(String(letter))
      snap(0.05)
    }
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

  func click(
    _ name: String, in window: NSWindow, choosing item: String? = nil
  ) async throws {
    // The buttons of a Thumbnail are there only under the pointer.
    if window.title == "Thumbnail" {
      await glide(to: CGPoint(x: window.frame.midX, y: window.frame.midY), in: window)
    }
    let control = try await user.control(name, in: window)
    await glide(to: control.center, in: window)
    try await hold(0.3)
    try await user.click(name, in: window, choosing: item)
  }

  /// Slow at both ends, as a hand moves.
  private static func path(from start: CGPoint, to end: CGPoint) -> [CGPoint] {
    let distance = hypot(end.x - start.x, end.y - start.y)
    let count = max(1, min(16, Int(distance / 32)))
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
    context.scaleBy(x: size.width / view.width, y: size.height / view.height)
    context.translateBy(x: -view.minX, y: -view.minY)
    context.draw(background, in: CGRect(origin: .zero, size: size))
    for window in user.windows.reversed() {
      guard let image = user.clearDrawing(of: window) else { continue }
      context.saveGState()
      if window is EditorWindow || window.title == "Board" {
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
    drawKeys(in: context)
    return context.makeImage()
  }

  /// An empty frame, with places as on the screen.
  private func canvas() -> CGContext? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext.canvas(
        width: Int(size.width), height: Int(size.height), in: space,
        layout: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.interpolationQuality = .high
    return context
  }

  private func drawKeys(in context: CGContext) {
    guard let keys else { return }
    let text = NSAttributedString(
      string: keys,
      attributes: [
        .font: NSFont.systemFont(ofSize: 40, weight: .semibold), .foregroundColor: NSColor.black,
      ])
    let line = text.size()
    let box = CGRect(
      x: (size.width - line.width) / 2 - 32, y: 56, width: line.width + 64, height: 84)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: box, xRadius: 20, yRadius: 20).fill()
    text.draw(at: CGPoint(x: box.minX + 32, y: box.midY - line.height / 2))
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
