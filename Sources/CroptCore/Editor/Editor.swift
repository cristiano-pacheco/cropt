import CoreGraphics
import Foundation
import Observation

/// One open Editor: a Capture being cropped and annotated.
///
/// `ImageEditing` has the tools. This adds what belongs to the Capture: its history, its Thumbnail
/// and its Exports. `AppController` handles copying, saving, dragging out and closing.
@MainActor
@Observable
public final class Editor: ImageEditing, Identifiable {
  /// Tells one Editor from another while Cropt runs.
  public struct ID: Hashable, Sendable {
    let number: Int
  }

  /// Tells this Editor from the others.
  public nonisolated let id: ID
  /// The title of the window and its name in the menu. The size helps to tell Editors apart.
  public var title: String {
    let size = renderer.imageBounds.size
    return "Editor \(id.number) (\(Int(size.width)) × \(Int(size.height)))"
  }

  /// What Cropt remembers about the Capture. Its Exports keep it.
  let info: CaptureInfo
  /// The Thumbnail of the same Capture. It is on screen whenever this Editor does not have the
  /// keyboard.
  public let thumbnail: Thumbnail.ID

  private let original: EditorContent
  /// The original and every version that was exported, or was about to be.
  private var images: [(content: EditorContent, id: Export.ID)]
  private var savedImages: Set<Export.ID>
  private var history = EditHistory<EditorContent>()

  /// Opens the Capture of `thumbnail`, whose original pixels are in `image`, as the user left it.
  /// `settings` say with which tool and styles it starts.
  init(id: ID, image: ImageLevels, of thumbnail: Thumbnail, settings: AppSettings) {
    self.id = id
    info = thumbnail.original.info
    self.thumbnail = thumbnail.id
    let edits = thumbnail.edits
    let original = EditorContent(crop: CGRect(origin: .zero, size: image.size))
    self.original = original
    images = edits?.images ?? [(original, thumbnail.original.id)]
    savedImages = thumbnail.savedImages
    super.init(
      AnnotatedImage(
        image, pixelsPerPoint: thumbnail.original.info.pixelsPerPoint,
        key: edits?.redactionKey ?? RedactionKey(), content: edits?.content),
      settings: settings)
  }

  // MARK: Undo

  override func recordStep(from before: EditorContent) {
    history.record(before)
  }

  /// Whether there is a change to undo. While cropping, only those of the session count.
  public var canUndo: Bool { canUndoUnfinished ?? !history.earlier.isEmpty }
  /// Whether there is a change to redo.
  public var canRedo: Bool { canRedoUnfinished ?? !history.later.isEmpty }

  /// Takes the last change back. During a drag or while typing, takes back only that.
  public func undo() {
    if !undoUnfinished(), let previous = history.undo(from: content) { show(previous) }
  }

  /// Makes the last undone change again.
  public func redo() {
    guard canRedo else { return }
    if !redoUnfinished(), let next = history.redo(from: content) { show(next) }
  }

  // MARK: Export

  /// What is being made from the image now, so its button can show that it takes a while.
  public internal(set) var runningAction: EditorAction?
  /// How often the user pinned the image.
  public internal(set) var pinCount = 0

  /// Whether the image is as it was captured.
  var isUnchanged: Bool { content.looksSame(as: original) }

  /// What the user just did with success, for a moment, when the Editor stays open after it. Its
  /// button says "Copied" or "Saved" meanwhile.
  public internal(set) var confirmed: EditorAction?

  /// How large the image is on screen without enlarging it, in points.
  var sizeOnScreen: CGSize {
    CGSize(
      width: content.crop.width / info.pixelsPerPoint,
      height: content.crop.height / info.pixelsPerPoint)
  }

  /// Tells what the window shows from other images, or `nil` when nobody started to export it.
  var imageID: Export.ID? { images.first { $0.content.looksSame(as: content) }?.id }

  /// Whether the user saved what the window shows.
  public var isSaved: Bool { imageID.map(savedImages.contains) ?? false }

  /// Remembers that the user saved this version.
  func didSave(_ image: Export.ID) {
    savedImages.insert(image)
  }

  /// What the Editor shows now, ready to be exported even if the user goes on editing.
  func makeSnapshot() -> EditorSnapshot {
    let id = imageID ?? Export.ID()
    if imageID == nil { images.append((content, id)) }
    return EditorSnapshot(image: image, info: info, imageID: id)
  }

  /// What opens the same Annotations again after this Editor closed.
  var edits: EditedCapture {
    EditedCapture(content: content, images: images, redactionKey: image.redactionKey)
  }
}
