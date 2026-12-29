import CoreGraphics

/// A tool of the Editor. It decides what a drag on the image does.
///
/// To add one, write an extension with a `static let` beside its Annotation, and add it to its
/// group in `EditorToolGroups.swift`.
public struct EditorTool: Identifiable, Sendable {
  /// The name the user reads.
  public let title: String
  /// The name of the SF Symbol on its button.
  public let symbol: String
  /// The key that chooses the tool, in lower case.
  public let key: Character
  /// Whether the window shows what the crop leaves out.
  var showsWholeImage = false
  /// Whether an Editor can open with it. Set it to `false` for a tool that is needed only now and
  /// then and has to be left again.
  var canStart = true
  /// Whether it takes hold of the selected Annotation. The others always draw, or take hold of any.
  var movesSelected = false
  /// The kind of Annotation it draws, or `nil`. It decides what the toolbar offers.
  var kind: (any Annotation.Type)?
  /// Starts a drag, or returns `nil` when there is nothing to take hold of.
  let makeDrag: @Sendable (EditorPress) -> (any EditorDrag)?

  /// Tells one tool from another.
  public var id: String { title }

  /// Takes hold of what is under the pointer. Without anything there, the view pans.
  public static let select = EditorTool(title: "Select", symbol: "cursorarrow", key: "v") {
    SelectionDrag($0)
  }

  /// Changes the crop.
  public static let crop = EditorTool(
    title: "Crop", symbol: "crop", key: "c", showsWholeImage: true, canStart: false
  ) { CropDrag($0) }

  /// Makes a tool that draws one Annotation with each drag. It can also take hold of the selected one,
  /// so the user can correct what was just drawn.
  static func drawing<Kind: DrawnByDragging>(
    _ kind: Kind.Type, title: String, symbol: String, key: Character
  ) -> EditorTool {
    EditorTool(title: title, symbol: symbol, key: key, movesSelected: true, kind: kind) {
      SelectionDrag(selectedAt: $0) ?? DrawingDrag<Kind>($0)
    }
  }
}

extension EditorTool: Hashable {
  /// Tools are the same when they have the same name.
  public static func == (one: EditorTool, other: EditorTool) -> Bool {
    one.id == other.id
  }

  /// Follows `==`.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(id)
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
  /// The Annotation that was selected before the press.
  let selected: (any Annotation)?
  /// How to draw a new Annotation of the tool's kind.
  let style: AnnotationStyle
  /// The image itself, for what looks at its pixels.
  let levels: ImageLevels
  /// Whether the user has yet to draw the crop.
  var isCropUntouched = false
  /// The topmost Annotation under the pointer, or `nil`.
  let topmost: (any Annotation)?

  /// One point on screen, in pixels of the image.
  var pointLength: CGFloat { tolerance / ImageEditing.pointerTolerance }

  /// How far `other` is from the press.
  func distance(to other: CGPoint) -> CGVector {
    CGVector(dx: other.x - point.x, dy: other.y - point.y)
  }
}

/// One drag with a tool, from press to release. The Editor makes one undo step of it.
protocol EditorDrag {
  /// The Annotation to select from the press on, or `nil` to select none.
  var selection: AnnotationID? { get }
  /// The text to write in once the pointer is released, or `nil` for all other drags.
  var textToWrite: TextAnnotation? { get }
  /// What the content becomes when the pointer is at `point`. It starts from the content at the
  /// press, and is asked at the press too, so a click can place something. A drag that needs the
  /// whole way of the pointer, such as a pencil, can collect it here.
  mutating func content(at point: CGPoint) -> EditorContent
  /// The same with the keys held then. Drags that no key changes leave it out.
  mutating func content(at point: CGPoint, with modifiers: DragModifiers) -> EditorContent
}

extension EditorDrag {
  /// Most drags select nothing, and write nothing.
  var selection: AnnotationID? { nil }
  var textToWrite: TextAnnotation? { nil }

  mutating func content(at point: CGPoint, with modifiers: DragModifiers) -> EditorContent {
    content(at: point)
  }
}

extension Annotation {
  /// What VoiceOver calls it: the name of its tool, and what it says.
  public var spokenName: String {
    let name = EditorTool.all.first { $0.kind == type(of: self) }?.title ?? "Annotation"
    guard let text = (self as? TextAnnotation)?.text, !text.isEmpty else { return name }
    return "\(name) “\(text)”"
  }
}
