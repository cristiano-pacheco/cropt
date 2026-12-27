import CoreGraphics
import ScreenCaptureKit

/// Checks that ScreenCaptureKit can capture a display from inside the App Sandbox.
///
/// It prints only sizes and a colour count. The image is never saved or printed.
@MainActor
enum CaptureProbe {
  static func run() async -> Int32 {
    guard CGPreflightScreenCaptureAccess() else {
      report("screen recording permission: NOT GRANTED")
      // Adds CroptProbe to the Screen Recording list, so the user can turn it on.
      CGRequestScreenCaptureAccess()
      report("capture: NOT OBSERVED")
      return 2
    }
    report("screen recording permission: granted")

    do {
      let content = try await SCShareableContent.current
      report("displays: \(content.displays.count), windows: \(content.windows.count)")
      guard let display = content.displays.first else {
        report("capture: FAILED, no display")
        return 1
      }

      let filter = SCContentFilter(display: display, excludingWindows: [])
      let configuration = SCStreamConfiguration()
      configuration.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
      configuration.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: configuration)

      let colors = distinctColors(in: image)
      report("image: \(image.width)x\(image.height) px, scale \(filter.pointPixelScale)")
      report("distinct colours in a 64x64 reduction: \(colors)")
      // A blocked or blank capture has a single colour.
      report(colors > 1 ? "capture: PASSED" : "capture: FAILED, blank image")
      return colors > 1 ? 0 : 1
    } catch {
      report("capture: FAILED, \(error)")
      return 1
    }
  }

  private static func distinctColors(in image: CGImage) -> Int {
    let side = 64
    let context = unsafe CGContext(
      data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    guard let context else { return 0 }
    context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    guard let data = context.makeImage()?.dataProvider?.data as Data? else { return 0 }

    let pixels = stride(from: 0, to: data.count - 3, by: 4).map { start in
      data[start..<start + 3].reduce(0) { $0 << 8 | Int($1) }
    }
    return Set(pixels).count
  }
}
