import AppKit

@testable import CroptCore

/// What a display shows in the picture tests: an app that looks like a real one, on a wallpaper. The
/// colours of `Picture.ofPlaces` find a pixel that is off, but nobody can judge a design on them.
///
/// The content is made up.
@MainActor
enum ExampleScreen: Sendable {
  /// The usual app, the same at night, and one so tall that a Thumbnail shows only its top.
  case light, dark, tall
  /// The weather app of the films in the README. `ExampleApp.swift` draws it.
  case launch, prototype, shipped

  /// Larger than the usual test screen, so the example image fits in an Editor at 100%.
  nonisolated static let size = CGSize(width: 1728, height: 1117)

  /// The films have a smaller display, so Cropt is larger in them.
  nonisolated var displaySize: CGSize {
    switch self {
    case .light, .dark, .tall: Self.size
    case .launch, .prototype, .shipped: CGSize(width: 1280, height: 800)
    }
  }

  /// The window of the example app, in points from the top left corner of the display.
  var page: CGRect {
    switch self {
    case .light, .dark: CGRect(x: 240, y: 160, width: 950, height: 550)
    case .tall: CGRect(x: 240, y: 20, width: 950, height: 1080)
    case .launch: CGRect(x: 190, y: 120, width: 900, height: 536)
    case .prototype, .shipped: CGRect(x: 500, y: 180, width: 280, height: 400)
    }
  }

  /// A small part of the page.
  static let button = CGRect(x: 240 + 794, y: 160 + 20, width: 136, height: 64)

  func picture(scale: CGFloat) -> Picture? {
    let (width, height) = (Int(displaySize.width * scale), Int(displaySize.height * scale))
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext.canvas(
        width: width, height: height, in: space, layout: CGImageAlphaInfo.premultipliedLast.rawValue
      )
    else { return nil }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    switch self {
    case .light, .dark, .tall:
      drawWallpaper()
      context.translateBy(x: page.minX, y: page.minY)
      drawPage(height: page.height)
    case .launch, .prototype, .shipped:
      drawApp()
    }
    return context.makeImage().flatMap(Picture.init)
  }

  /// The page as if it had no end, `width` by `height` pixels.
  static func longPage(width: Int, height: Int) -> Picture? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext.canvas(
        width: width, height: height, in: space, layout: CGImageAlphaInfo.premultipliedLast.rawValue
      )
    else { return nil }
    let scale = CGFloat(width) / 950
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    ExampleScreen.light.drawPage(height: CGFloat(height) / scale)
    return context.makeImage().flatMap(Picture.init)
  }

  private func drawWallpaper() {
    let colors = [Self.color(0xDFE6F4), Self.color(0xC3D1E6)]
    NSGradient(colors: colors)?.draw(in: CGRect(origin: .zero, size: Self.size), angle: 60)
  }

  // MARK: The page

  private var isDark: Bool { self == .dark }
  private var text: NSColor { Self.color(isDark ? 0xECECF1 : 0x24252A) }
  private var secondary: NSColor { Self.color(isDark ? 0xA2A4AE : 0x6C6E78) }
  private var card: NSColor { Self.color(isDark ? 0x262830 : 0xF8F9FB) }

  private func drawPage(height: CGFloat) {
    fill(0, 0, 950, height, Self.color(isDark ? 0x1C1D24 : 0xFFFFFF))
    fill(0, 0, 200, height, Self.color(isDark ? 0x282A33 : 0xF2F3F6))
    fill(20, 26, 22, 22, Self.color(0x5B6CF0), radius: 6)
    write("Northwind", 50, 37, 14, .semibold)
    let places = ["Overview", "Orders", "Invoices", "Customers", "Reports", "Settings"]
    for (index, name) in places.enumerated() {
      let y = 84 + CGFloat(index) * 34
      let isOpen = name == "Invoices"
      if isOpen { fill(10, y - 15, 180, 30, Self.color(isDark ? 0x3A3D4A : 0xE1E4EC), radius: 7) }
      write(name, 24, y, 13, isOpen ? .semibold : .regular)
    }

    write("Invoices", 232, 46, 24, .bold)
    write("March 2026", 232, 72, 12, color: secondary)
    fill(806, 36, 112, 32, Self.color(0x3E54D8), radius: 8)
    write("New invoice", 862, 52, 13, .semibold, color: .white, align: 0.5)
    let sums = [("Paid", "$ 18,240"), ("Open", "$ 4,910"), ("Overdue", "$ 1,248")]
    for (index, (name, sum)) in sums.enumerated() {
      let x = 232 + CGFloat(index) * 233
      fill(x, 92, 220, 74, card, radius: 10)
      write(name, x + 16, 112, 12, color: secondary)
      let late = Self.color(isDark ? 0xFF8A7A : 0xC0392B)
      write(sum, x + 16, 139, 21, .semibold, color: name == "Overdue" ? late : text)
    }
    let customers = ["Contoso", "Fabrikam", "Litware", "Adatum"]
    for index in 0..<Int((height - 184) / 44) {
      let y = 184 + CGFloat(index) * 44
      fill(232, y, 686, 36, card, radius: 7)
      write("INV-\(1041 + index)", 248, y + 18, 13, .semibold)
      write(customers[index % customers.count], 356, y + 18, 13)
      write("billing\(index + 1)@example.com", 520, y + 18, 13, color: secondary)
      write("$ \(423 + index * 37).00", 902, y + 18, 13, .medium, align: 1)
    }
  }

  func fill(
    _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: NSColor,
    radius: CGFloat = 0
  ) {
    color.setFill()
    NSBezierPath(
      roundedRect: CGRect(x: x, y: y, width: width, height: height), xRadius: radius,
      yRadius: radius
    ).fill()
  }

  /// `y` is the middle of the line, and `align` the part of the text left of `x`.
  func write(
    _ string: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat,
    _ weight: NSFont.Weight = .regular, color: NSColor? = nil, align: CGFloat = 0
  ) {
    let line = NSAttributedString(
      string: string,
      attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color ?? text,
      ])
    let box = line.size()
    line.draw(at: CGPoint(x: x - box.width * align, y: y - box.height / 2))
  }

  static func color(_ hex: Int) -> NSColor {
    func part(_ shift: Int) -> CGFloat { CGFloat(hex >> shift & 0xFF) / 255 }
    return NSColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: 1)
  }
}
