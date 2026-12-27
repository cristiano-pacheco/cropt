import CoreGraphics

/// How the user wants images to leave Cropt. It is the same for copying, saving and dragging.
struct ExportOptions: Equatable, Sendable {
  let format: ImageFormat
  let scalesTo1x: Bool
  let convertsToSRGB: Bool
  let addsBorder: Bool
}

extension AppSettings {
  /// The user's options, as they are now.
  var exportOptions: ExportOptions { exportOptions(as: self[.imageFormat]) }

  /// The user's options, with another format than the one for files.
  func exportOptions(as format: ImageFormat) -> ExportOptions {
    ExportOptions(
      format: format, scalesTo1x: self[.scalesTo1x], convertsToSRGB: self[.convertsToSRGB],
      addsBorder: self[.addsBorder])
  }
}

extension CGImage {
  /// Draws the image as `options` say. Returns the image itself when they change nothing.
  ///
  /// The order matters. The image is scaled first, so the border stays one pixel wide. Colours
  /// change in the same step, so the image is drawn only once. The encoder comes last, and puts
  /// white behind what is transparent in a JPG.
  func applying(_ options: ExportOptions, pixelsPerPoint: CGFloat) -> CGImage? {
    // Never enlarged: a capture from a standard display is already 1x.
    let scale = options.scalesTo1x ? min(1, 1 / pixelsPerPoint) : 1
    let changesColours = options.convertsToSRGB && colorSpace?.name != CGColorSpace.sRGB
    guard scale < 1 || changesColours || options.addsBorder else { return self }

    let border = options.addsBorder ? 1 : 0
    // Around the image, not over it, so the outer pixels of the Capture stay visible.
    let area = CGRect(
      x: border, y: border, width: max(1, Int((CGFloat(width) * scale).rounded())),
      height: max(1, Int((CGFloat(height) * scale).rounded())))
    let size = (width: Int(area.width) + 2 * border, height: Int(area.height) + 2 * border)
    let canvas =
      changesColours
      ? CGColorSpace(name: CGColorSpace.sRGB).flatMap {
        makeCanvas(width: size.width, height: size.height, in: $0)
      } : makeCanvas(width: size.width, height: size.height)
    guard let canvas else { return nil }
    canvas.interpolationQuality = .high
    canvas.draw(self, in: area)
    if options.addsBorder {
      // Fills what is between two rectangles. A line of one pixel would have soft edges.
      canvas.setFillColor(Self.borderColor)
      canvas.addRects([CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height), area])
      canvas.fillPath(using: .evenOdd)
    }
    return canvas.makeImage()
  }

  /// Visible on a white page and on a black one.
  private static let borderColor = CGColor(srgbRed: 0.6, green: 0.6, blue: 0.6, alpha: 1)
}
