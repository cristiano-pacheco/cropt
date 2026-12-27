import CoreGraphics

/// A tool of the Editor. It decides what a drag on the image does.
///
/// To add one, write an extension with a `static let` beside its Annotation, and add it to `all`.
public struct EditorTool: Identifiable, Sendable {
  /// The name the user reads.
  public let title: String
  /// The name of the SF Symbol on its button.
  public let symbol: String
  /// The key that chooses the tool, in lower case.
  public let key: Character
  /// Whether the window shows what the crop leaves out.
  var showsWholeImage = false
  /// Starts a drag, or returns `nil` when there is nothing to take hold of.
  let makeDrag: @Sendable (EditorPress) -> (any EditorDrag)?

  /// Tells one tool from another.
  public var id: String { title }

  /// Every tool, in the order of the toolbar.
  public static let all = [select, crop]

  /// Takes hold of what is under the pointer. Without anything there, the view pans.
  public static let select = EditorTool(title: "Select", symbol: "cursorarrow", key: "v") { _ in
    nil
  }

  /// Changes the crop.
  public static let crop = EditorTool(
    title: "Crop", symbol: "crop", key: "c", showsWholeImage: true
  ) { CropDrag($0) }
}

extension EditorTool: Equatable {
  /// Tools are the same when they have the same name.
  public static func == (one: EditorTool, other: EditorTool) -> Bool {
    one.id == other.id
  }
}

/// Where and on what the user pressed the pointer.
struct EditorPress {
  let content: EditorContent
  /// In pixels of the original image, from its top left corner.
  let point: CGPoint
  /// How far a press may miss, in the same pixels.
  let tolerance: CGFloat
  let imageSize: CGSize
}

/// One drag with a tool, from press to release. The Editor makes one undo step of it.
protocol EditorDrag {
  /// What the content becomes when the pointer is at `point`.
  func content(at point: CGPoint) -> EditorContent
}
