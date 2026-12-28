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
  /// The title of the window and its name in the menu. The size helps to tell Editors apart.
  public var title: String {
    let size = renderer.imageBounds.size
    return "Editor \(id.number) (\(Int(size.width)) × \(Int(size.height)))"
  }
  /// Draws the image.
  public let renderer: EditorRenderer
  /// The crop and the Annotations as they are now.
  public private(set) var content: EditorContent
  /// What a drag on the image does.
  public private(set) var tool: EditorTool
  /// Whether the user types into the image. Then letters do not choose tools.
  public var isTyping: Bool { typing != nil }

  /// What Cropt remembers about the Capture. Its Exports keep it.
  let info: CaptureInfo
  /// The Thumbnail the Capture came from, or `nil` when the Editor was opened another way.
  let thumbnail: Thumbnail.ID?
  /// The newest Export, which replaces the Capture in its Thumbnail.
  private(set) var lastExport: EditorExport?

  private let original: EditorContent
  /// The original and every version that was exported, or was about to be.
  private var images: [(content: EditorContent, id: Export.ID)]
  private var exported: [EditorContent] = []
  private var saved: EditorContent?
  /// Whether the newest copy or save did not work.
  private var lastExportFailed = false
  private var nextExportNumber = 1
  private var history = EditHistory()
  /// The drag in progress, with the content before it.
  private var running: (drag: any EditorDrag, before: EditorContent, selection: AnnotationID?)?
  /// The text being written. `content` always has what was typed so far.
  private var typing: Typing?
  /// The Annotation the user chose. It is not part of `content`, so undo does not change it, and
  /// the Annotation may be gone.
  private var selection: AnnotationID?
  /// The style of new Annotations.
  private var styles: NewAnnotationStyles

  /// Opens `capture`, whose pixels are in `image`, with `tool`, and draws with `styles` until
  /// the user changes them.
  init(
    id: ID, image: ImageLevels, capture: Export, thumbnail: Thumbnail.ID?, tool: EditorTool,
    styles: NewAnnotationStyles
  ) {
    self.id = id
    self.tool = tool
    self.styles = styles
    self.renderer = EditorRenderer(image, pixelsPerPoint: capture.info.pixelsPerPoint)
    info = capture.info
    self.thumbnail = thumbnail
    original = EditorContent(crop: CGRect(origin: .zero, size: image.size))
    content = original
    images = [(original, capture.id)]
  }

  // MARK: Tools

  /// The part of the image to show, in pixels of the original. The crop tool shows all of it.
  public var shownArea: CGRect {
    tool.showsWholeImage ? renderer.imageBounds : content.crop
  }

  /// Changes the tool. Only the select tool keeps the selection.
  public func choose(_ tool: EditorTool) {
    endAction()
    self.tool = tool
    if tool != .select { selection = nil }
  }

  /// Leaves what the user is doing, one thing at a time: the typing, then the drag, then the tool,
  /// then the selection. What was typed stays.
  public func stepBack() {
    if isTyping {
      finishTyping()
    } else if running != nil {
      cancelDrag()
    } else if tool != .select {
      choose(.select)
    } else {
      selection = nil
    }
  }

  /// Changes the tool to the one with this key. Returns whether it did: there may be no such tool,
  /// or the user may be typing.
  @discardableResult
  public func chooseTool(withKey key: String) -> Bool {
    guard !isTyping,
      let tool = EditorTool.all.first(where: { String($0.key) == key.lowercased() })
    else { return false }
    choose(tool)
    return true
  }

  /// What the crop tool would take hold of at `point`.
  public func cropPart(at point: CGPoint, tolerance: CGFloat) -> CropPart {
    CropPart(at: point, of: content.crop, tolerance: tolerance)
  }

  // MARK: The selection

  /// The Annotation the user chose, or `nil`.
  public var selectedAnnotation: (any Annotation)? {
    typing?.text ?? content.annotation(selection)
  }

  /// What the pointer would take hold of at `point`, or `nil` when it is no Annotation.
  public func annotationPart(at point: CGPoint, tolerance: CGFloat) -> AnnotationPart? {
    let hit = content.hit(at: point, tolerance: tolerance, selected: selectedAnnotation)
    if let handle = hit?.handle { return .handle(handle.kind) }
    return hit != nil && tool == .select ? .body : nil
  }

  /// Deletes the selected Annotation.
  public func deleteSelection() {
    change { [selection] in $0.annotations.removeAll { $0.id == selection } }
  }

  // MARK: Style

  /// What the user can change about the selected Annotation, or else about the next one.
  public var styleControls: StyleControls {
    guard let kind = styledKind else { return .none }
    var controls = kind.controls
    controls.sizes?.options = styles.scale.sizes(of: kind)
    return controls
  }

  /// The style of the selected Annotation, or else of the next one.
  public var style: AnnotationStyle { selectedAnnotation?.style ?? styles[tool.kind] }

  /// Changes the style of the selected Annotation, as one step to undo, and of the next ones.
  public func restyle(_ body: (inout AnnotationStyle) -> Void) {
    cancelDrag()
    guard let kind = styledKind else { return }
    body(&styles[kind])
    guard typing == nil else { return changeTyping { body(&$0.style) } }
    guard var annotation = selectedAnnotation else { return }
    body(&annotation.style)
    change { $0.replace(with: annotation) }
  }

  /// A picture of what `option` looks like for the kind that the toolbar is about, or `nil` when a
  /// symbol explains it better. It is `size` points large, with `scale` pixels for each point, and
  /// its lines are `thickness` points thick.
  public func example(
    of option: AnnotationChoice.Option, for choice: AnnotationChoice, size: CGSize, scale: CGFloat,
    thickness: CGFloat, color: AnnotationColor
  ) -> CGImage? {
    var style = AnnotationStyle()
    style.color = color
    style.thickness = thickness
    // An outline would not show on the white of the toolbar.
    style.leastOutline = nil
    style[choice] = option
    let box = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: thickness / 2 + 1)
    guard let example = styledKind?.example(in: box, style: style),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext.canvas(
        width: Int(size.width * scale), height: Int(size.height * scale), in: space,
        layout: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.translateBy(x: 0, y: size.height * scale)
    context.scaleBy(x: scale, y: -scale)
    renderer.drawExample(example, in: context)
    return context.makeImage()
  }

  private var styledKind: (any Annotation.Type)? {
    selectedAnnotation.map { type(of: $0) } ?? tool.kind
  }

  // MARK: Typing

  /// The text the user is writing, or `nil`.
  public var typingField: TypingField? { typing.map { TypingField($0.text) } }

  /// Replaces what is written. Call it after every key, with all of the text.
  public func write(_ text: String) {
    changeTyping { $0.text = text }
  }

  /// Starts typing in the text at `point`. Returns `false` when something else is there.
  public func editText(at point: CGPoint, tolerance: CGFloat) -> Bool {
    edit(content.annotation(at: point, tolerance: tolerance))
  }

  /// Starts typing in the selected text. Returns `false` when no text is selected.
  public func editSelectedText() -> Bool {
    edit(selectedAnnotation)
  }

  /// Ends the typing. All of it is one step to undo. A text without letters is not kept.
  public func finishTyping() {
    guard let typing else { return }
    self.typing = nil
    if content != typing.before { history.record(typing.before) }
  }

  /// Ends what the user is in the middle of: typed text stays, and a drag is undone.
  private func endAction() {
    finishTyping()
    cancelDrag()
  }

  private func edit(_ annotation: (any Annotation)?) -> Bool {
    guard let text = annotation as? TextAnnotation else { return false }
    endAction()
    selection = text.id
    typing = Typing(in: text, of: content)
    return true
  }

  private func changeTyping(_ body: (inout TextAnnotation) -> Void) {
    typing?.change(body)
    if let new = typing?.content, new != content { content = new }
  }

  // MARK: The pointer
  // All points are in pixels of the original image, from its top left corner.

  /// Starts a drag with the tool. Returns `false` when there is nothing to take hold of there.
  ///
  /// `tolerance` is how far the pointer may miss, in the same pixels.
  public func press(at point: CGPoint, tolerance: CGFloat) -> Bool {
    cancelDrag()
    if let typing {
      finishTyping()
      // Beside the text, a click only ends the typing. The next one starts another text.
      if tool == .text, typing.text.isVisible { return true }
    }
    let press = EditorPress(
      content: content, point: point, tolerance: tolerance, imageSize: renderer.imageBounds.size,
      selected: selectedAnnotation, style: styles[tool.kind])
    guard let drag = tool.makeDrag(press) else {
      selection = nil
      return false
    }
    running = (drag, content, selection)
    selection = drag.selection
    self.drag(to: point)  // A click alone can place something, such as a Counter.
    return true
  }

  /// Follows the pointer to `point`.
  public func drag(to point: CGPoint) {
    guard let new = running?.drag.content(at: point) else { return }
    if new != content { content = new }
  }

  /// Ends the drag. All of it is one step to undo.
  public func release() {
    guard let running else { return }
    self.running = nil
    if content != running.before { history.record(running.before) }
    if let text = running.drag.textToWrite { typing = Typing(in: text, of: content) }
  }

  /// Ends the drag and puts everything back as it was before.
  private func cancelDrag() {
    guard let running else { return }
    self.running = nil
    content = running.before
    selection = running.selection
  }

  // MARK: Changes

  /// Makes one change that the user can undo.
  public func change(_ body: (inout EditorContent) -> Void) {
    endAction()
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
  public var canUndo: Bool { isTyping || !history.earlier.isEmpty }
  /// Whether there is a change to redo. New text takes its place, as any other change does.
  public var canRedo: Bool {
    !history.later.isEmpty && (typing.map { $0.before == content } ?? true)
  }

  /// Takes the last change back. During a drag or while typing, takes back only that.
  public func undo() {
    guard running == nil else { return cancelDrag() }
    if let typing {
      finishTyping()
      if content == typing.before { return }
    }
    if let previous = history.undo(from: content) { content = previous }
  }

  /// Makes the last undone change again.
  public func redo() {
    guard canRedo else { return }
    endAction()
    if let next = history.redo(from: content) { content = next }
  }

  // MARK: Export

  /// What is being made from the image now, so its button can show that it takes a while.
  public internal(set) var runningAction: EditorAction?
  /// How often the user pinned the image.
  public internal(set) var pinCount = 0

  /// Whether closing now would lose changes: they have never left Cropt.
  public var hasUnexportedChanges: Bool {
    !isUnchanged && !hasExportedContent
  }

  /// Whether the image is as it was when the Editor opened.
  var isUnchanged: Bool { content.looksSame(as: original) }

  /// Whether the user tried to export the image and it did not work, and no Thumbnail has it.
  var isLastChanceToExport: Bool { thumbnail == nil && lastExportFailed }

  /// Tells what the window shows from other images, or `nil` when nobody
  /// started to export it.
  var imageID: Export.ID? { images.first { $0.content.looksSame(as: content) }?.id }

  private var hasExportedContent: Bool {
    exported.contains { $0.looksSame(as: content) }
  }

  /// Whether what the window shows is what the user saved last.
  public var isSaved: Bool {
    saved?.looksSame(as: content) == true
  }

  /// Remembers that `export` left Cropt.
  func didExport(_ export: EditorExport, asFile isSaved: Bool = false) {
    lastExportFailed = false
    exported.append(export.content)
    if isSaved { saved = export.content }
    // A slow save can end after a newer version was copied.
    if export.number > (lastExport?.number ?? 0) { lastExport = export }
  }

  /// Remembers that a copy or save did not work, so closing does not lose the only copy.
  func exportFailed() {
    lastExportFailed = true
  }

  /// What the Editor shows now, ready to be exported even if the user goes on editing.
  func makeSnapshot() -> EditorSnapshot {
    let id = imageID ?? Export.ID()
    if imageID == nil { images.append((content, id)) }
    return EditorSnapshot(
      content: content, renderer: renderer, info: info, imageID: id, number: takeExportNumber())
  }

  /// A number higher than all before, for the image that the user exports now.
  func takeExportNumber() -> Int {
    defer { nextExportNumber += 1 }
    return nextExportNumber
  }

  /// Whether the newest Export is also the one saved last.
  var isLastExportSaved: Bool {
    guard let saved, let lastExport else { return false }
    return saved.looksSame(as: lastExport.content)
  }
}
