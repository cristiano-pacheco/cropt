import CoreGraphics
import Foundation
import Observation

/// One open Editor: a Capture being cropped and annotated.
///
/// The window shows `content` through `renderer` and reports the pointer with `press`, `drag` and
/// `release`. `AppController` handles copying, saving, dragging out and closing.
@MainActor
@Observable
public final class Editor: Identifiable {
  /// Tells one Editor from another while Cropt runs.
  public struct ID: Hashable, Sendable {
    let number: Int
  }

  /// Tells this Editor from the others.
  public nonisolated let id: ID
  /// Draws the image.
  public let renderer: EditorRenderer
  /// The crop and the Annotations as they are now.
  public private(set) var content: EditorContent
  /// What a drag on the image does.
  public private(set) var tool = EditorTool.select

  /// When the Capture was taken. Files are named after it.
  let takenAt: Date
  /// The Thumbnail the Capture came from, or `nil` when the Editor was opened another way.
  let thumbnail: Thumbnail.ID?
  /// The newest Export, which replaces the Capture in its Thumbnail.
  private(set) var lastExport: EditorExport?

  private let original: EditorContent
  private var exported: [EditorContent] = []
  private var saved: EditorContent?
  private var history = EditHistory()
  /// The drag in progress, with the content before it.
  private var running: (drag: any EditorDrag, before: EditorContent)?

  init(id: ID, image: ImageLevels, takenAt: Date, thumbnail: Thumbnail.ID?) {
    self.id = id
    self.renderer = EditorRenderer(image)
    self.takenAt = takenAt
    self.thumbnail = thumbnail
    original = EditorContent(crop: CGRect(origin: .zero, size: image.size))
    content = original
  }

  // MARK: Tools

  /// The part of the image to show, in pixels of the original. The crop tool shows all of it.
  public var shownArea: CGRect {
    tool.showsWholeImage ? renderer.imageBounds : content.crop
  }

  /// Changes the tool.
  public func choose(_ tool: EditorTool) {
    cancelDrag()
    self.tool = tool
  }

  /// Changes the tool to the one with this key. Returns whether there is one.
  @discardableResult
  public func chooseTool(withKey key: String) -> Bool {
    guard let tool = EditorTool.all.first(where: { String($0.key) == key.lowercased() }) else {
      return false
    }
    choose(tool)
    return true
  }

  /// What the crop tool would take hold of at `point`.
  public func cropPart(at point: CGPoint, tolerance: CGFloat) -> CropPart {
    CropPart(at: point, of: content.crop, tolerance: tolerance)
  }

  // MARK: The pointer
  // All points are in pixels of the original image, from its top left corner.

  /// Starts a drag with the tool. Returns `false` when there is nothing to take hold of there.
  ///
  /// `tolerance` is how far the pointer may miss, in the same pixels.
  public func press(at point: CGPoint, tolerance: CGFloat) -> Bool {
    cancelDrag()
    let press = EditorPress(
      content: content, point: point, tolerance: tolerance, imageSize: renderer.imageBounds.size)
    guard let drag = tool.makeDrag(press) else { return false }
    running = (drag, content)
    return true
  }

  /// Follows the pointer to `point`.
  public func drag(to point: CGPoint) {
    guard let running else { return }
    let new = running.drag.content(at: point)
    if new != content { content = new }
  }

  /// Ends the drag. All of it is one step to undo.
  public func release() {
    guard let running else { return }
    self.running = nil
    if content != running.before { history.record(running.before) }
  }

  /// Ends the drag and puts everything back as it was before.
  public func cancelDrag() {
    guard let running else { return }
    self.running = nil
    content = running.before
  }

  // MARK: Changes

  /// Makes one change that the user can undo.
  public func change(_ body: (inout EditorContent) -> Void) {
    cancelDrag()
    var new = content
    body(&new)
    guard new != content else { return }
    history.record(content)
    content = new
  }

  /// Makes the crop keep the proportions of `ratio`, now and in later drags.
  public func chooseCropRatio(_ ratio: CropRatio) {
    let image = renderer.imageBounds.size
    change {
      $0.cropRatio = ratio
      $0.crop = CropGeometry(image: image, ratio: ratio.value(for: image)).fitting($0.crop)
    }
  }

  /// Makes the crop the whole image again.
  public func resetCrop() {
    change {
      $0.crop = original.crop
      $0.cropRatio = .free
    }
  }

  /// Whether there is a change to undo.
  public var canUndo: Bool { !history.earlier.isEmpty }
  /// Whether there is a change to redo.
  public var canRedo: Bool { !history.later.isEmpty }

  /// Takes the last change back. During a drag, takes back only the drag.
  public func undo() {
    guard running == nil else { return cancelDrag() }
    if let previous = history.undo(from: content) { content = previous }
  }

  /// Makes the last undone change again.
  public func redo() {
    cancelDrag()
    if let next = history.redo(from: content) { content = next }
  }

  // MARK: Export

  /// Whether closing now would lose changes: they have never left Cropt.
  public var hasUnexportedChanges: Bool {
    !content.looksSame(as: original) && !exported.contains { $0.looksSame(as: content) }
  }

  /// Whether what the window shows is what the user saved last.
  public var isSaved: Bool {
    saved?.looksSame(as: content) == true
  }

  /// Remembers that `export` left Cropt.
  func didExport(_ export: EditorExport, asFile isSaved: Bool = false) {
    exported.append(export.content)
    if isSaved { saved = export.content }
    lastExport = export
  }

  /// Whether the newest Export is also the one saved last.
  var isLastExportSaved: Bool {
    guard let saved, let lastExport else { return false }
    return saved.looksSame(as: lastExport.content)
  }
}

/// An Export, with the content it was made from.
struct EditorExport: Sendable {
  let content: EditorContent
  let export: Export

  /// Draws and encodes `content`. Returns `nil` when macOS cannot do it.
  init?(of content: EditorContent, with renderer: EditorRenderer, takenAt: Date) {
    guard let image = renderer.flatImage(of: content),
      let export = Export(encoding: image, takenAt: takenAt)
    else { return nil }
    self.content = content
    self.export = export
  }

  /// The same, away from the main thread because large images take a while.
  @concurrent
  static func make(
    of content: EditorContent, with renderer: EditorRenderer, takenAt: Date
  ) async -> EditorExport? {
    EditorExport(of: content, with: renderer, takenAt: takenAt)
  }
}
