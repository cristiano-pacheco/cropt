import CoreGraphics
import CoreMedia
import CroptCore
import ScreenCaptureKit
import VideoToolbox

/// Turns the video ScreenCaptureKit sends into separate images. macOS sends one only when
/// something in the area changed.
///
/// The media types are C APIs, so every `unsafe` call they need stays in this file.
final class AreaStream: NSObject, SCStreamOutput, SCStreamDelegate, Sendable {
  private static let queue = DispatchQueue(label: "Cropt.AreaStream", qos: .userInteractive)

  private let continuation: AsyncThrowingStream<CGImage, any Error>.Continuation

  private init(_ continuation: AsyncThrowingStream<CGImage, any Error>.Continuation) {
    self.continuation = continuation
  }

  /// Sends images of `area` to `continuation` until the current task is cancelled.
  @MainActor
  static func run(
    _ area: AreaSelection, filter: SCContentFilter,
    into continuation: AsyncThrowingStream<CGImage, any Error>.Continuation
  ) async throws {
    let configuration = SCStreamConfiguration()
    let scale = CGFloat(filter.pointPixelScale)
    // One pixel of the image for each pixel of the display, or scrolling would blur the rows.
    configuration.sourceRect = area.rect
    configuration.width = Int((area.rect.width * scale).rounded())
    configuration.height = Int((area.rect.height * scale).rounded())
    configuration.captureResolution = .best
    configuration.pixelFormat = kCVPixelFormatType_32BGRA
    // The property does not keep the name alive. This one is a constant, so it always lives.
    unsafe configuration.colorSpaceName = CGColorSpace.displayP3
    configuration.showsCursor = false
    configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    // One image is being joined and one waits, while macOS draws the next ones.
    configuration.queueDepth = 5

    let receiver = AreaStream(continuation)
    let stream = SCStream(filter: filter, configuration: configuration, delegate: receiver)
    try stream.addStreamOutput(receiver, type: .screen, sampleHandlerQueue: queue)
    try await stream.startCapture()
    while !Task.isCancelled {
      // Cancelling ends the sleep early, and the loop ends.
      try? await Task.sleep(for: .seconds(3600))
    }
    // Fails when macOS stopped the stream first. It is stopped either way.
    try? await stream.stopCapture()
    // Apple does not say whether the stream keeps the receiver alive, so this does.
    withExtendedLifetime(receiver) {}
  }

  func stream(
    _ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
    of type: SCStreamOutputType
  ) {
    guard type == .screen, isComplete(sampleBuffer), let pixels = sampleBuffer.imageBuffer else {
      return
    }
    var image: CGImage?
    let status = unsafe VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image)
    guard status == noErr, let image, let colorSpace = CGColorSpace(name: CGColorSpace.displayP3),
      let tagged = image.copy(colorSpace: colorSpace)
    else {
      continuation.finish(throwing: ScreenCaptureError.failed)
      return
    }
    continuation.yield(tagged)
  }

  func stream(_ stream: SCStream, didStopWithError error: any Error) {
    continuation.finish(throwing: ScreenCaptureError(error))
  }

  /// Whether the buffer holds a new image. macOS also reports when nothing changed.
  private func isComplete(_ sampleBuffer: CMSampleBuffer) -> Bool {
    let attachments =
      CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
      as? [[SCStreamFrameInfo: Any]]
    guard let status = attachments?.first?[.status] as? Int else { return false }
    return SCFrameStatus(rawValue: status) == .complete
  }
}

extension ScreenCaptureError {
  /// Sorts an error from ScreenCaptureKit.
  init(_ error: any Error) {
    switch error {
    case let error as ScreenCaptureError: self = error
    case SCStreamError.userDeclined: self = .permissionDenied
    default: self = .failed
    }
  }
}
