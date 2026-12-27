import CoreGraphics
import Foundation

extension CGImage {
  /// Cuts off the fully transparent rows and columns at the edges, away from the main thread
  /// because large images take a while. Returns `nil` when nothing is left.
  @concurrent
  func trimmed() async -> CGImage? {
    guard
      let canvas = unsafe CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
    else { return nil }
    canvas.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let alphas = canvas.makeImage()?.dataProvider?.data as Data? else { return nil }
    let rowLength = canvas.bytesPerRow

    func rowIsVisible(_ row: Int) -> Bool {
      let start = row * rowLength
      return alphas[start..<(start + width)].contains { $0 > 0 }
    }
    guard let top = (0..<height).first(where: rowIsVisible),
      let bottom = (0..<height).last(where: rowIsVisible)
    else { return nil }

    func columnIsVisible(_ column: Int) -> Bool {
      (top...bottom).contains { alphas[$0 * rowLength + column] > 0 }
    }
    guard let left = (0..<width).first(where: columnIsVisible),
      let right = (0..<width).last(where: columnIsVisible)
    else { return nil }
    return cropping(
      to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1))
  }
}
