// Draws the icon of the app and writes Support/AppIcon.icns:
//   swift scripts/make-icon.swift
//
// Run it again only after changing the drawing. The result is kept in Git.
import AppKit
import SwiftUI

/// The side of the drawing. Every size is this one, scaled.
let side: CGFloat = 1024
let white = color(0xFFFFFF)

func color(_ hex: Int, alpha: CGFloat = 1) -> CGColor {
  CGColor(
    srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
    blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// The square with soft corners that macOS gives to every icon. With any other shape, macOS 26 puts
/// the icon on a gray plate.
func plate() -> CGPath {
  RoundedRectangle(cornerRadius: 185.4, style: .continuous)
    .path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath
}

/// The two corners of a crop tool, around a lighter image.
func drawCrop(in context: CGContext) {
  let low: CGFloat = 352
  let high: CGFloat = 672
  let beyond: CGFloat = 120
  context.setFillColor(color(0xFFFFFF, alpha: 0.2))
  context.fill(CGRect(x: low, y: low, width: high - low, height: high - low))
  context.setStrokeColor(white)
  context.setLineWidth(68)
  context.setLineCap(.round)
  context.setLineJoin(.round)
  context.addLines(between: [
    CGPoint(x: low, y: high + beyond), CGPoint(x: low, y: low), CGPoint(x: high + beyond, y: low),
  ])
  context.strokePath()
  context.addLines(between: [
    CGPoint(x: low - beyond, y: high), CGPoint(x: high, y: high),
    CGPoint(x: high, y: low - beyond),
  ])
  context.strokePath()
}

func icon(pixels: Int) -> CGImage? {
  guard let space = CGColorSpace(name: CGColorSpace.sRGB),
    let context = CGContext(
      data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
    let blue = CGGradient(
      colorsSpace: space, colors: [color(0x4B9DFF), color(0x0A50D8)] as CFArray,
      locations: [0, 1])
  else { return nil }
  let scale = CGFloat(pixels) / side
  context.scaleBy(x: scale, y: scale)

  context.saveGState()
  // Shadows ignore the scale of the context.
  context.setShadow(
    offset: CGSize(width: 0, height: -10 * scale), blur: 22 * scale, color: color(0, alpha: 0.3))
  context.addPath(plate())
  context.fillPath()
  context.restoreGState()

  context.saveGState()
  context.addPath(plate())
  context.clip()
  context.drawLinearGradient(
    blue, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
  context.restoreGState()

  drawCrop(in: context)
  return context.makeImage()
}

let folder = FileManager.default.temporaryDirectory
  .appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }

for points in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    guard let image = icon(pixels: points * scale),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { fatalError("Could not draw the icon at \(points * scale) pixels.") }
    let suffix = scale == 2 ? "@2x" : ""
    try png.write(to: folder.appending(path: "icon_\(points)x\(points)\(suffix).png"))
  }
}

let iconutil = try Process.run(
  URL(filePath: "/usr/bin/iconutil"),
  arguments: ["--convert", "icns", "--output", "Support/AppIcon.icns", folder.path()])
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed.") }
print("ok: Support/AppIcon.icns")
