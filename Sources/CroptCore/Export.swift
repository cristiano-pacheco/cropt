import CoreGraphics
import Foundation
import ImageIO

/// The flat image that leaves the app by copy, save or drag.
///
/// All three get their data from `data(as:)`, so it is the place to change how images leave.
struct Export: Sendable {
  /// When the Capture was taken. Files are named after it.
  let takenAt: Date
  /// The whole image at full resolution. Kept as a PNG, which takes far less memory than pixels.
  private let png: Data

  /// Prepares `image`, away from the main thread because large images take a while. Returns `nil`
  /// when macOS cannot encode it.
  @concurrent
  init?(of image: CGImage, takenAt: Date) async {
    self.init(encoding: image, takenAt: takenAt)
  }

  /// The same, here and now.
  init?(encoding image: CGImage, takenAt: Date) {
    guard let png = image.encoded(as: .png) else { return nil }
    self.png = png
    self.takenAt = takenAt
  }

  /// The file to write, or `nil` when macOS cannot encode the image.
  func data(as format: ImageFormat) -> Data? {
    guard format != .png else { return png }
    return image()?.encoded(as: format)
  }

  private func image() -> CGImage? {
    guard let source = CGImageSourceCreateWithData(png as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }

  /// The whole image, away from the main thread.
  @concurrent
  func imageInBackground() async -> CGImage? {
    image()
  }

  /// The same as `data(as:)`, away from the main thread.
  @concurrent
  func dataInBackground(as format: ImageFormat) async -> Data? {
    data(as: format)
  }
}
