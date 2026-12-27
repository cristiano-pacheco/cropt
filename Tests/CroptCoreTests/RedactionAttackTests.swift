import CoreGraphics
import CoreText
import CroptCore
import Foundation
import Testing

/// Tries to read hidden text back, as someone with the file and Cropt's source code would.
///
/// The attacker has every advantage: the font, its size, the exact position, all that is around the
/// text, and a list of 100 passwords with the right one in it.
@MainActor
@Suite("Attacks on a Redaction")
struct RedactionAttackTests {
  /// The text is always at the same place of the box. A capture with only the text has the least
  /// around it to hide it with.
  private static let box = CGRect(x: 8, y: 0, width: 96, height: 24)
  private static let tile = 8
  private static let attempts = 12

  private nonisolated static let heights = [24, 64]

  /// What each password looks like before it is hidden, in shades from 0 to 255.
  private let passwords: [String]
  /// The averages of each tile of an ordinary mosaic of each password.
  private let templates: [[Double]]

  init() throws {
    let letters = Array("abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    passwords = (0..<100).map { _ in
      String((0..<8).compactMap { _ in letters.randomElement() })
    }
    templates = try passwords.map {
      try Self.averages(of: KnownImage.rows(of: Self.image(of: $0, height: 24)))
    }
  }

  private static func image(of text: String, height: Int) throws -> CGImage {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: 112, height: height, bitsPerComponent: 8,
      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    let canvas = try #require(context)
    canvas.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    canvas.fill(CGRect(x: 0, y: 0, width: 112, height: height))
    let font = CTFontCreateWithName("Helvetica" as CFString, 18, nil)
    let key = NSAttributedString.Key(kCTFontAttributeName as String)
    canvas.textPosition = CGPoint(x: 10, y: height - 18)
    CTLineDraw(
      CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [key: font])),
      canvas)
    return try #require(canvas.makeImage())
  }

  /// The average of each tile in the box: what an ordinary mosaic shows.
  private static func averages(of rows: [[KnownImage.Pixel]]) -> [Double] {
    stride(from: Int(box.minY), to: Int(box.maxY), by: tile).flatMap { top in
      stride(from: Int(box.minX), to: Int(box.maxX), by: tile).map { left in
        var sum = 0
        for row in rows[top..<(top + tile)] {
          for pixel in row[left..<(left + tile)] {
            sum += Int(pixel.red) + Int(pixel.green) + Int(pixel.blue)
          }
        }
        return Double(sum) / Double(3 * tile * tile)
      }
    }
  }

  /// The password whose mosaic looks most like `seen`. Compares only the differences between tiles
  /// when `ignoresBrightness`, or else only the brightness of the whole box.
  private func guess(from seen: [Double], ignoresBrightness: Bool) -> Int? {
    func mean(_ tiles: [Double]) -> Double { tiles.reduce(0, +) / Double(tiles.count) }
    func distance(to template: [Double]) -> Double {
      let shift = mean(seen) - mean(template)
      guard ignoresBrightness else { return abs(shift) }
      return zip(seen, template).reduce(0) { $0 + ($1.0 - $1.1 - shift) * ($1.0 - $1.1 - shift) }
    }
    let distances = templates.map(distance)
    return distances.indices.min { distances[$0] < distances[$1] }
  }

  @Test("The attack reads every password from an ordinary mosaic, so it would notice a weak one")
  func attackWorks() {
    for index in 0..<Self.attempts {
      // Rounded, as in a file.
      let seen = templates[index].map { $0.rounded() }
      #expect(guess(from: seen, ignoresBrightness: true) == index)
    }
  }

  @Test(
    "The same attack does no better than chance on a Redaction", arguments: RedactionTests.methods,
    heights)
  func redactionResists(method: AnnotationChoice.Option, height: Int) async throws {
    var hits = [0, 0]
    for index in 0..<Self.attempts {
      let image = try Self.image(of: passwords[index], height: height)
      let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
      let editor = try await cropt.edit(width: 112, height: height)
      editor.chooseTool(withKey: "b")
      editor.restyle { $0[.method] = method }
      editor.drag(from: Self.box.origin, to: CGPoint(x: Self.box.maxX, y: Self.box.maxY))
      await cropt.controller.perform(.copy, in: editor)
      let png = try #require(cropt.clipboard.png)
      let seen = try Self.averages(of: KnownImage.rows(of: KnownImage.decode(png)))

      if guess(from: seen, ignoresBrightness: true) == index { hits[0] += 1 }
      if guess(from: seen, ignoresBrightness: false) == index { hits[1] += 1 }
    }
    // By chance, 4 or more of 12 happen about 5 times in a million.
    #expect(hits[0] <= 3, "From the pattern of the tiles")
    #expect(hits[1] <= 3, "From how dark the box is")
  }
}
