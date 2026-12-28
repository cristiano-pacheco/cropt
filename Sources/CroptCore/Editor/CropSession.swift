import CoreGraphics
import Foundation

/// The time from choosing the crop tool until the user applies or cancels the crop.
///
/// Inside it, undo goes through its own steps. For the Editor, all of it is one step.
struct CropSession: Sendable {
  /// One version of the crop.
  private struct Version {
    let content: EditorContent
    let isTouched: Bool
  }

  /// How long after a key the next one belongs to the same step, in seconds.
  private static let nudgePause: TimeInterval = 1

  /// The content before the session.
  let before: EditorContent
  /// The tool to give back at the end.
  let previousTool: EditorTool
  private let image: CGRect
  /// Whether the user dragged or typed. A crop from an earlier session counts, because it is there
  /// to be corrected.
  private var isTouched: Bool
  private var history = EditHistory<Version>()
  private var lastNudge: TimeInterval?

  init(from content: EditorContent, previousTool: EditorTool, image: CGRect) {
    before = content
    self.previousTool = previousTool
    self.image = image
    isTouched = content.crop != image
  }

  /// Whether a drag inside draws a new crop. A crop of the whole image has nowhere to move, and one
  /// that only came from choosing a ratio is not where the user wants it yet.
  func isUntouched(_ crop: CGRect) -> Bool { !isTouched || crop == image }

  var canUndo: Bool { !history.earlier.isEmpty }
  var canRedo: Bool { !history.later.isEmpty }

  /// Remembers `content` as it was before a change. `isTouched` is what the change makes of the
  /// crop, or `nil` when it stays as it is.
  mutating func record(_ content: EditorContent, isTouched: Bool?) {
    history.record(Version(content: content, isTouched: self.isTouched))
    if let isTouched { self.isTouched = isTouched }
    lastNudge = nil
  }

  /// The same for an arrow key pressed at `time`. Keys that follow each other are one step.
  mutating func recordNudge(_ content: EditorContent, at time: TimeInterval) {
    let isNext = lastNudge.map { time - $0 <= Self.nudgePause } ?? false
    if !isNext { record(content, isTouched: true) }
    lastNudge = time
  }

  mutating func undo(from current: EditorContent) -> EditorContent? {
    let version = Version(content: current, isTouched: isTouched)
    return history.undo(from: version).map { show($0) }
  }

  mutating func redo(from current: EditorContent) -> EditorContent? {
    let version = Version(content: current, isTouched: isTouched)
    return history.redo(from: version).map { show($0) }
  }

  private mutating func show(_ version: Version) -> EditorContent {
    isTouched = version.isTouched
    lastNudge = nil
    return version.content
  }
}
