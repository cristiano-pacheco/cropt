import CoreGraphics
import Foundation
import ImageIO

/// What Cropt remembers about a Capture besides its pixels. None of it is written inside a file.
struct CaptureInfo: Sendable {
  /// Tells one Capture from another. Every edited version keeps it.
  struct ID: Hashable, Sendable {
    private let value = UUID()
  }

  let id = ID()
  /// When the Capture was taken. Files are named after it.
  let takenAt: Date
  /// How many pixels fit in one point: 2 for what a Retina display showed.
  let pixelsPerPoint: CGFloat
  /// What the user called it, or `nil` for the usual name.
  var name: String?
}

/// The flat image that leaves the app by copy, save or drag.
///
/// All three get their data from `data(with:)`, so it is the place to change how images leave.
struct Export: Identifiable, Sendable {
  /// Tells one image from another. Copies of an Export keep it, because their pixels are the same.
  struct ID: Hashable, Sendable {
    private let value = UUID()
  }

  let id: ID
  var info: CaptureInfo
  /// The whole image at full resolution, without the user's options. Kept as a PNG, which takes far
  /// less memory than pixels.
  private let png: Data
  /// The file for one set of options, when it was made in advance.
  private var ready: (options: ExportOptions, data: Data)?

  /// Prepares `image`, away from the main thread because large images take a while. Returns `nil`
  /// when macOS cannot encode it.
  @concurrent
  init?(of image: CGImage, info: CaptureInfo) async {
    self.init(encoding: image, info: info)
  }

  /// The same, here and now. Give the `id` of an earlier Export when the image is the same.
  init?(encoding image: CGImage, info: CaptureInfo, id: ID = ID()) {
    guard let png = image.encoded(as: .png) else { return nil }
    self.id = id
    self.png = png
    self.info = info
  }

  /// The file to write, or `nil` when macOS cannot make it.
  func data(with options: ExportOptions) -> Data? {
    if let ready, ready.options == options { return ready.data }
    guard let image = image(),
      let changed = image.applying(options, pixelsPerPoint: info.pixelsPerPoint)
    else { return nil }
    if changed === image, options.format == .png { return png }
    return changed.encoded(as: options.format)
  }

  /// The same as `data(with:)`, away from the main thread.
  @concurrent
  func dataInBackground(with options: ExportOptions) async -> Data? {
    data(with: options)
  }

  /// This Export with its file for `options` already made, away from the main thread.
  @concurrent
  func prepared(for options: ExportOptions) async -> Export? {
    guard let data = data(with: options) else { return nil }
    var export = self
    export.ready = (options, data)
    return export
  }

  /// Whether `prepared(for:)` was called with these options.
  func isPrepared(for options: ExportOptions) -> Bool {
    ready?.options == options
  }

  /// The whole image, without the user's options.
  func image() -> CGImage? {
    guard let source = CGImageSourceCreateWithData(png as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }

  /// The same as `image()`, away from the main thread.
  @concurrent
  func imageInBackground() async -> CGImage? {
    image()
  }
}
