import CoreGraphics
import Observation

/// The tools of the Editor on the Board, with their styles, the selected Annotation and the typing.
///
/// They work on `BoardSurface`. After each change `Board` decides what every Annotation belongs to,
/// and keeps the steps to undo. The window reports the pointer to `Board` and not here.
@MainActor
@Observable
public final class BoardTools: ImageEditing {
  /// What the user can choose on the Board, in the order of the bar.
  public static let all: [EditorTool] = EditorTool.marking.filter {
    ![.redaction, .filledRectangle, .spotlight].contains($0)
  }

  @ObservationIgnored weak var board: Board?
  /// Whether it is taking over what the Board has, so the Board has nothing to learn from it.
  @ObservationIgnored private var isFollowing = false

  init(settings: AppSettings) {
    super.init(
      AnnotatedImage(
        ImageLevels(blank: BoardSurface.size), pixelsPerPoint: BoardSurface.pixelsPerPoint),
      settings: settings, startingWith: .select)
  }

  override var tools: [EditorTool] { Self.all }

  override public func choose(_ tool: EditorTool) {
    board?.applyCrop()
    super.choose(tool)
  }

  /// The key of the crop tool crops the chosen image.
  @discardableResult
  override public func chooseTool(withKey key: String) -> Bool {
    guard !isTyping, key.lowercased() == String(EditorTool.crop.key) else {
      return super.chooseTool(withKey: key)
    }
    board?.startCrop()
    return board?.crop != nil
  }

  override func topmost(at point: CGPoint, tolerance: CGFloat) -> (any Annotation)? {
    content.annotation(board?.content.annotation(at: point, tolerance: tolerance))
  }

  override func didChange() {
    if !isFollowing { board?.toolsChanged() }
  }

  override func typingEnded() { board?.typingEnded() }

  override func recordStep(from before: EditorContent) {
    board?.recordToolStep()
  }

  /// Shows the Annotations as the Board has them now, and makes new ones fit `size`, that of all
  /// images in points.
  func follow(_ annotations: [any Annotation], size: CGSize) {
    isFollowing = true
    defer { isFollowing = false }
    if !content.annotations.isEqual(to: annotations) {
      var new = content
      new.annotations = annotations
      show(new)
    }
    fit(MarkScale(boardSize: size, pixelsPerPoint: BoardSurface.pixelsPerPoint))
  }
}
