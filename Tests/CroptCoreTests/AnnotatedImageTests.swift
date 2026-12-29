import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Puts the image of an Editor on a larger surface, as the Board does, and reads the pixels there.
@MainActor
@Suite("An annotated image at any place and scale")
struct AnnotatedImageTests {
  private let box = CGRect(x: 30, y: 20, width: 41, height: 23)
  /// Smaller, the same and larger. Only at 1 do the edges fall on whole pixels.
  nonisolated static let scales: [CGFloat] = [0.23, 0.61, 1, 1.7]

  private func open(_ image: CGImage) async throws -> (cropt: InMemoryCropt, editor: Editor) {
    let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
    let size = CGSize(width: image.width, height: image.height)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))
    return (cropt, try await cropt.editNewestThumbnail())
  }

  /// A white image of 120 x 80 pixels with `color` in `area`.
  private func page(with color: CGColor, in area: CGRect) throws -> CGImage {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let white = try KnownImage.make(
      width: 120, height: 80, filledWith: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
      in: space)
    return try surface(width: 120, height: 80) {
      $0.draw(white, in: CGRect(x: 0, y: 0, width: 120, height: 80))
      $0.setFillColor(color)
      $0.fill(area)
    }
  }

  /// A drawing whose y grows downwards.
  private func surface(
    width: Int, height: Int, _ draw: (CGContext) throws -> Void
  ) throws -> CGImage {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let canvas = try #require(context)
    canvas.translateBy(x: 0, y: CGFloat(height))
    canvas.scaleBy(x: 1, y: -1)
    try draw(canvas)
    return try #require(canvas.makeImage())
  }

  /// What `image` looks like on a surface, at a place between whole pixels unless `scale` is 1.
  private func placed(_ image: AnnotatedImage, scale: CGFloat) throws -> [[KnownImage.Pixel]] {
    let crop = image.content.crop
    let start = scale == 1 ? CGPoint(x: 7, y: 5) : CGPoint(x: 7.4, y: 5.7)
    return try KnownImage.rows(
      of: surface(width: 240, height: 160) {
        let area = CGRect(
          origin: start, size: CGSize(width: crop.width * scale, height: crop.height * scale))
        #expect(image.draw(in: area, on: $0))
      })
  }

  @Test("At its own size it is, pixel for pixel, the Export, also after the Editor closed")
  func sameAsExport() async throws {
    let made = try await open(KnownImage.make(width: 120, height: 80, blue: 90))
    made.editor.chooseTool(withKey: "b")
    made.editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
    made.editor.chooseTool(withKey: "a")
    made.editor.drag(from: CGPoint(x: 20, y: 60), to: CGPoint(x: 60, y: 30))
    made.editor.change { $0.annotations.append(MirrorAnnotation(bounds: box)) }
    made.editor.choose(.crop)
    #expect(made.editor.resizeCrop(toWidth: 90))
    made.editor.applyCrop()
    let exported = try await made.cropt.exportedRows(of: made.editor)
    let image = made.editor.image
    await made.cropt.controller.perform(.close, in: made.editor)

    let rows = try placed(image, scale: 1)

    #expect(rows[5..<85].map { Array($0[7..<97]) } == exported)
  }

  @Test("A Filled Rectangle hides all beneath it at every scale", arguments: scales)
  func hides(scale: CGFloat) async throws {
    var results: [[[KnownImage.Pixel]]] = []
    for color in [CGColor(gray: 0, alpha: 1), CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)] {
      let made = try await open(page(with: color, in: box))
      made.editor.chooseTool(withKey: "f")
      made.editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
      results.append(try placed(made.editor.image, scale: scale))
    }
    // The two images differ only in what is hidden, so nothing may tell them apart.
    #expect(results[0] == results[1])
  }

  @Test("A Redaction shows no more at another scale than in the Export", arguments: scales)
  func redaction(scale: CGFloat) async throws {
    let green = CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
    let made = try await open(page(with: green, in: box))
    made.editor.chooseTool(withKey: "b")
    made.editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
    let hidden = made.editor.image
    await made.cropt.controller.perform(.copy, in: made.editor)

    // An image that never had the secret: the one that left Cropt.
    let exported = try KnownImage.decode(try #require(made.cropt.clipboard.png))
    let clean = try await open(exported)

    #expect(try placed(hidden, scale: scale) == placed(clean.editor.image, scale: scale))
  }

  @Test("What a crop cut leaves no trace at its edges at any scale", arguments: scales)
  func crop(scale: CGFloat) async throws {
    var results: [[[KnownImage.Pixel]]] = []
    for color in [CGColor(gray: 0, alpha: 1), CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)] {
      let made = try await open(page(with: color, in: CGRect(x: 0, y: 0, width: 30, height: 80)))
      made.editor.choose(.crop)
      #expect(made.editor.resizeCrop(toWidth: 60))  // From 30 to 90.
      made.editor.applyCrop()
      results.append(try placed(made.editor.image, scale: scale))
    }
    #expect(results[0] == results[1])
  }

  @Test("Annotations use all the pixels of a larger drawing, also above a Filled Rectangle")
  func sharp() async throws {
    let made = try await open(page(with: CGColor(gray: 1, alpha: 1), in: .zero))
    made.editor.chooseTool(withKey: "f")
    made.editor.drag(from: CGPoint(x: 100, y: 60), to: CGPoint(x: 110, y: 70))
    made.editor.change {
      $0.annotations.append(StampAnnotation(bounds: CGRect(x: 10.5, y: 10, width: 20, height: 9)))
    }
    let image = made.editor.image

    let rows = try KnownImage.rows(
      of: surface(width: 240, height: 160) {
        #expect(image.draw(in: CGRect(x: 0, y: 0, width: 240, height: 160), on: $0))
      })

    #expect(rows[30][20] == KnownImage.Pixel(red: 255, green: 255, blue: 255))
    #expect(rows[30][21] == KnownImage.Pixel(red: 255, green: 0, blue: 0))
  }
}
