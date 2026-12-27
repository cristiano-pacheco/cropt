import CoreGraphics

/// How a Scrolling Capture is going.
public struct ScrollingProgress: Sendable {
  enum Status: Equatable, Sendable {
    /// Every frame so far has its place.
    case joining
    /// The last frame has no reliable place. The image is as it was before.
    case lost
    /// The image cannot grow any more.
    case full
    /// macOS stopped sending frames.
    case interrupted
    /// The user chose Finish, and Cropt is making the Thumbnail.
    case finishing
  }

  let status: Status
  let width: Int
  let height: Int
  /// A small picture of the end of the joined image, or `nil` before the first frame.
  public let preview: CGImage?

  /// The size of the joined image, in pixels, such as `640 × 4800`.
  public var dimensions: String { "\(width) × \(height)" }

  /// What the user should know or do now.
  public var message: String {
    switch status {
    case .joining: "Scroll down slowly inside the blue border."
    case .lost: "Cannot join this part. Scroll back a little, then go slower."
    case .full: "The image has reached its largest size. Click Finish to keep it."
    case .interrupted: "macOS stopped the capture. Click Finish to keep this image."
    case .finishing: "Preparing the image…"
    }
  }

  /// Whether the message needs the user's attention.
  public var isWarning: Bool {
    switch status {
    case .joining, .finishing: false
    case .lost, .full, .interrupted: true
    }
  }

  /// Whether the user can still choose Finish or Cancel.
  public var canChoose: Bool { status != .finishing }

  func finishing() -> ScrollingProgress {
    ScrollingProgress(status: .finishing, width: width, height: height, preview: preview)
  }
}

/// How the user ends a Scrolling Capture.
public enum ScrollingChoice: Equatable, Sendable {
  /// Keep the joined image.
  case finish
  /// Discard it.
  case cancel
}

/// What Cropt needs to show while the user scrolls: a border around the area, the preview, and the
/// Finish and Cancel buttons.
///
/// None of it may take the keyboard or keep the pointer from the area, because the user scrolls the
/// app underneath. Finish works from the first progress on, when there is an image to keep.
@MainActor
public protocol ScrollingControlsPresenting: AnyObject {
  /// Shows the controls for a new Scrolling Capture of `area`.
  func open(around area: AreaSelection)
  /// Replaces what the controls say.
  func show(_ progress: ScrollingProgress)
  /// Waits for the user to choose. Returns `cancel` when the controls close first.
  func userChoice() async -> ScrollingChoice
  /// Takes the controls off the screen. Does nothing when they are closed.
  func close()
}

/// One Scrolling Capture, from the first frame to the user's choice.
@MainActor
struct ScrollingSession {
  let screen: any ScreenCapturing
  let controls: any ScrollingControlsPresenting
  /// The most rows of pixels the image can have.
  let tallestImage: Int
  /// Runs when the first image arrives. From then on, there is something to lose.
  let whenStarted: () -> Void

  /// The largest preview, in pixels: sharp on a Retina display, which has 2 pixels per point.
  private static let previewSize: CGSize = {
    let size = ScrollingControlsLayout().previewSize
    return CGSize(width: size.width * 2, height: size.height * 2)
  }()

  /// Joins what `area` shows until the user chooses. Returns `nil` when the user cancels.
  ///
  /// It leaves the controls open, so the user sees that Cropt is still busy.
  func capture(_ area: AreaSelection) async throws -> Capture? {
    controls.open(around: area)
    let joiner = ScrollJoiner(
      scale: area.display.scale, tallestImage: tallestImage, previewSize: Self.previewSize)
    let joining = Task { try await join(area, with: joiner) }
    let choice = await controls.userChoice()
    // Ends the frames. The one being joined now still counts.
    joining.cancel()
    let progress = try await joining.value
    guard choice == .finish else { return nil }

    guard let progress, let image = await joiner.image else { throw ScreenCaptureError.failed }
    controls.show(progress.finishing())
    return Capture(image: image, pixelsPerPoint: area.display.scale)
  }

  /// Returns the last progress, or `nil` when no frame came.
  private func join(
    _ area: AreaSelection, with joiner: ScrollJoiner
  ) async throws -> ScrollingProgress? {
    var latest: ScrollingProgress?
    do {
      for try await frame in screen.frames(of: area) {
        let progress = try await joiner.add(frame)
        if latest == nil { whenStarted() }
        latest = progress
        controls.show(progress)
      }
    } catch {
      guard latest != nil else {
        // There is nothing to keep. Closing the controls ends the wait for the user.
        controls.close()
        throw error
      }
      let progress = await joiner.interrupt()
      latest = progress
      controls.show(progress)
    }
    return latest
  }
}
