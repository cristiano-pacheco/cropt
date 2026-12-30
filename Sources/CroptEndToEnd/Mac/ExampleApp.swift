import AppKit

@testable import CroptCore

/// The weather app in the films of the README, from the first sketch to the day of its launch, and
/// the chat where the image ends up. All of it is made up.
extension ExampleScreen {
  private static let ink = color(0x1D2238)
  private static let quiet = color(0x6B7088)
  private static let edge = color(0xE2E4EE)
  private static let violet = color(0x6C4DF2)

  func drawApp() {
    Self.drawDesktop(displaySize)
    drawWindow(page)
    move(to: page) {
      switch self {
      case .launch: drawLaunch()
      case .prototype: drawPrototype()
      case .shipped: drawShipped()
      case .light, .dark, .tall: break
      }
    }
  }

  /// The first idea of the app, on paper.
  static func sketch(scale: CGFloat) -> Picture? {
    let size = ExampleScreen.shipped.page.size
    return drawing(size, scale: scale) { ExampleScreen.shipped.drawSketch() }.flatMap(Picture.init)
  }

  /// A chat in which `picture` was just pasted, under `message`.
  func chat(_ channel: String, _ message: String, with picture: CGImage, scale: CGFloat) -> CGImage?
  {
    let size = displaySize
    return Self.drawing(size, scale: scale) {
      Self.drawDesktop(size)
      let room = CGSize(width: 900, height: 530)
      let ratio = min(room.width / CGFloat(picture.width), room.height / CGFloat(picture.height))
      let image = CGRect(
        x: 74, y: 124, width: CGFloat(picture.width) * ratio,
        height: CGFloat(picture.height) * ratio)
      let window = CGRect(
        x: (size.width - image.width - 110) / 2, y: (size.height - image.height - 164) / 2,
        width: image.width + 110, height: image.height + 164)
      drawWindow(window)
      move(to: window) {
        write(channel, window.width / 2, 20, 14, .semibold, color: Self.ink, align: 0.5)
        fill(0, 39, window.width, 1, Self.edge)
        fill(24, 62, 38, 38, Self.violet, radius: 19)
        write("Y", 43, 81, 17, .bold, color: .white, align: 0.5)
        write("You", 74, 70, 14, .bold, color: Self.ink)
        write("just now", 106, 71, 11, color: Self.quiet)
        write(message, 74, 94, 17, color: Self.ink)
        let shape = NSBezierPath(roundedRect: image, xRadius: 10, yRadius: 10)
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        NSImage(cgImage: picture, size: image.size).draw(
          in: image, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
          hints: [.interpolation: NSImageInterpolation.high.rawValue])
        NSGraphicsContext.restoreGraphicsState()
        Self.edge.setStroke()
        shape.stroke()
      }
    }
  }

  /// Runs `draw` with places from the top left corner.
  private static func drawing(_ size: CGSize, scale: CGFloat, draw: () -> Void) -> CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext.canvas(
        width: Int(size.width * scale), height: Int(size.height * scale), in: space,
        layout: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.translateBy(x: 0, y: size.height * scale)
    context.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    draw()
    return context.makeImage()
  }

  // MARK: The day of the launch

  // Places to mark, from the corner of the page.
  static let newUsers = CGRect(x: 36, y: 96, width: 264, height: 92)
  static let peak = CGRect(x: 756, y: 230, width: 126, height: 296)
  static let revenue = CGRect(x: 612, y: 130, width: 142, height: 32)

  private func drawLaunch() {
    write("Skyglow", page.width / 2, 20, 14, .semibold, color: Self.ink, align: 0.5)
    fill(0, 39, page.width, 1, Self.edge)
    write("Today", 36, 74, 24, .bold, color: Self.ink)
    let sums = [
      ("New users", "10,482", "+ 2,140 %"), ("App Store rank", "# 3", "Weather"),
      ("Revenue", "$ 7,316", "+ 1,870 %"),
    ]
    for (index, (name, sum, more)) in sums.enumerated() {
      let x = 36 + CGFloat(index) * 282
      fill(x, 96, 264, 92, Self.color(0xF6F5FD), radius: 12)
      write(name, x + 18, 116, 13, .medium, color: Self.quiet)
      write(sum, x + 18, 146, 28, .bold, color: index == 0 ? Self.violet : Self.ink)
      write(more, x + 18, 172, 12, .semibold, color: Self.color(0x18794E))
    }

    write("New users, last 30 days", 36, 218, 14, .semibold, color: Self.ink)
    let base: CGFloat = 490
    for index in 0...3 {
      let y = base - CGFloat(index) * 80
      fill(76, y, 788, 1, Self.edge)
      write(index == 0 ? "0" : "\(index * 4)k", 62, y, 12, color: Self.quiet, align: 1)
    }
    let days: [CGFloat] = [
      4, 6, 5, 7, 6, 8, 7, 6, 9, 8, 7, 10, 9, 11, 8, 10, 12, 11, 9, 12, 13, 11, 14, 12, 15, 14, 18,
      62, 148, 226,
    ]
    for (index, height) in days.enumerated() {
      let bar = CGRect(x: 80 + CGFloat(index) * 26, y: base - height, width: 18, height: height)
      let isLate = index > 26
      let colors =
        isLate
        ? [Self.color(0xFF7A59), Self.violet] : [Self.color(0xCFC6FA), Self.color(0xCFC6FA)]
      NSGradient(colors: colors)?
        .draw(in: NSBezierPath(roundedRect: bar, xRadius: 4, yRadius: 4), angle: 90)
    }
    for (index, day) in [(0, "1 May"), (9, "10 May"), (19, "20 May"), (29, "30 May")] {
      write(day, 89 + CGFloat(index) * 26, 510, 12, color: Self.quiet, align: 0.5)
    }
  }

  // MARK: The app at three times
  // Each one has its parts at the same places, so everybody sees that it is the same app.

  private func drawSketch() {
    let size = page.size
    fill(0, 0, size.width, size.height, Self.color(0xFBF6E9))
    for y in stride(from: 20, to: size.height, by: 20) {
      fill(0, y, size.width, 1, Self.color(0xE6E3DA))
    }
    let pencil = Self.color(0x34363E)
    func scribble(_ points: [CGPoint], isClosed: Bool = false, width: CGFloat = 2.4) {
      // Twice, and never quite at the same place, as by hand.
      for round in 0..<2 {
        let path = NSBezierPath()
        path.lineWidth = width * (round == 0 ? 1 : 0.6)
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        let all = isClosed ? points + [points[0]] : points
        for (index, point) in all.enumerated() {
          let shift = CGFloat((index * 7 + round * 5) % 5) - 2
          let place = CGPoint(x: point.x + shift * 0.8, y: point.y - shift * 0.7)
          index == 0 ? path.move(to: place) : path.line(to: place)
        }
        pencil.setStroke()
        path.stroke()
      }
    }
    func circle(_ center: CGPoint, _ radius: CGFloat) {
      scribble(
        (0...24).map {
          let angle = CGFloat($0) / 24 * 2.08 * .pi
          return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        })
    }
    func note(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
      let font = NSFont(name: "Noteworthy-Bold", size: size) ?? .systemFont(ofSize: size)
      let line = NSAttributedString(
        string: text, attributes: [.font: font, .foregroundColor: pencil])
      line.draw(at: CGPoint(x: x - line.size().width / 2, y: y - line.size().height / 2))
    }
    note("Lisbon", 140, 38, 22)
    note("24°", 144, 92, 54)
    circle(CGPoint(x: 140, y: 188), 32)
    for index in 0..<8 {
      let angle = CGFloat(index) / 8 * 2 * .pi
      scribble([42, 56].map { CGPoint(x: 140 + cos(angle) * $0, y: 188 + sin(angle) * $0) })
    }
    let box = CGRect(x: 22, y: 296, width: 236, height: 84)
    scribble(
      [
        CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
        CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY),
      ], isClosed: true)
    for (index, degrees) in ["22°", "24°", "21°", "19°"].enumerated() {
      let x = 54 + CGFloat(index) * 57
      circle(CGPoint(x: x, y: 322), 9)
      note(degrees, x, 356, 16)
    }
    scribble((0...12).map { CGPoint(x: CGFloat($0) * 23.4, y: 272 - sin(CGFloat($0) * 0.6) * 9) })
  }

  private func drawPrototype() {
    let size = page.size
    let (dark, middle, light) = (Self.color(0x8D93A3), Self.color(0xC4C8D2), Self.color(0xE9EBF0))
    fill(0, 0, size.width, size.height, Self.color(0xF7F8FA))
    write("City", 140, 38, 18, .semibold, color: dark, align: 0.5)
    write("00°", 146, 92, 64, .light, color: dark, align: 0.5)
    fill(104, 152, 72, 72, middle, radius: 36)
    write("icon", 140, 188, 13, .medium, color: .white, align: 0.5)
    fill(0, 262, size.width, 138, light)
    fill(22, 296, 236, 84, .white, radius: 12)
    for index in 0..<4 {
      let x = 54 + CGFloat(index) * 57
      fill(x - 9, 313, 18, 18, middle, radius: 9)
      write("00°", x, 356, 15, .medium, color: dark, align: 0.5)
    }
  }

  private func drawShipped() {
    let size = page.size
    NSGradient(colors: [
      Self.color(0x3A3FBF), Self.color(0x8450DB), Self.color(0xF0719A), Self.color(0xFFB36B),
    ])?.draw(in: CGRect(origin: .zero, size: size), angle: 90)
    write("Lisbon", 140, 38, 20, .semibold, color: .white, align: 0.5)
    write("24°", 148, 92, 72, .light, color: .white, align: 0.5)
    for (radius, part) in [(62.0, 0.14), (48, 0.22)] {
      fill(
        140 - radius, 188 - radius, radius * 2, radius * 2,
        Self.color(0xFFE3A3).withAlphaComponent(part), radius: radius)
    }
    fill(106, 154, 68, 68, Self.color(0xFFE08A), radius: 34)
    drawHills(top: 252, height: 14, shift: 0, color: Self.color(0x9A4BA8))
    drawHills(top: 278, height: 12, shift: 2.2, color: Self.color(0x4F2E86))
    fill(22, 296, 236, 84, NSColor.white.withAlphaComponent(0.2), radius: 16)
    let hours = [("22°", 0xFFE08A), ("24°", 0xFFE08A), ("21°", 0xFFB08A), ("19°", 0xD9D4FF)]
    for (index, (degrees, color)) in hours.enumerated() {
      let x = 54 + CGFloat(index) * 57
      fill(x - 10, 312, 20, 20, Self.color(color), radius: 10)
      write(degrees, x, 356, 16, .semibold, color: .white, align: 0.5)
    }
  }

  private func drawHills(top: CGFloat, height: CGFloat, shift: CGFloat, color: NSColor) {
    let path = NSBezierPath()
    path.move(to: CGPoint(x: 0, y: page.height))
    for x in stride(from: CGFloat(0), through: page.width, by: 4) {
      path.line(to: CGPoint(x: x, y: top - sin(x / 42 + shift) * height))
    }
    path.line(to: CGPoint(x: page.width, y: page.height))
    color.setFill()
    path.fill()
  }

  // MARK: Shapes

  private static func drawDesktop(_ size: CGSize) {
    color(0xDCD6FB).setFill()
    CGRect(origin: .zero, size: size).fill()
    // Large plain shapes: a gradient over the whole display makes a GIF many times larger.
    for (x, y, radius, hex) in [
      (120.0, 760.0, 420.0, 0xC9DDFB), (1190, 60, 380, 0xFBD9DF), (1180, 60, 230, 0xFDE8D4),
    ] {
      color(hex).setFill()
      NSBezierPath(
        ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
      ).fill()
    }
  }

  /// A white window with its shadow. The large one has the three buttons of macOS.
  private func drawWindow(_ frame: CGRect) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowBlurRadius = 30
    shadow.shadowOffset = CGSize(width: 0, height: -10)
    shadow.set()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10).fill()
    NSGraphicsContext.restoreGraphicsState()
    guard frame.width > 400 else { return }
    for (index, hex) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
      fill(
        frame.minX + 14 + CGFloat(index) * 20, frame.minY + 14, 12, 12, Self.color(hex), radius: 6)
    }
  }

  /// Draws from the top left corner of `frame`, and only in it.
  private func move(to frame: CGRect, draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10).addClip()
    NSGraphicsContext.current?.cgContext.translateBy(x: frame.minX, y: frame.minY)
    draw()
  }
}
