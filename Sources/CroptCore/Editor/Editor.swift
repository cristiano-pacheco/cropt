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

  /// How far the pointer may miss what it takes hold of, in points on screen.
  public nonisolated static let pointerTolerance: CGFloat = 7
  /// The same for the handles of the selected Annotation.
  nonisolated static let handleReach: CGFloat = 10
  /// How long after an arrow key the next one belongs to the same step to undo, in seconds.
  private nonisolated static let nudgePause: TimeInterval = 1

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
  /// The Thumbnail of the same Capture. It is on screen whenever this Editor does not have the
  /// keyboard.
  let thumbnail: Thumbnail.ID

  private let original: EditorContent
  /// The original and every version that was exported, or was about to be.
  private var images: [(content: EditorContent, id: Export.ID)]
  private var savedImages: Set<Export.ID>
  private let redactionKey: RedactionKey
  private var history = EditHistory<EditorContent>()
  /// The crop being made, while the crop tool is chosen.
  private var cropSession: CropSession?
  /// The drag in progress, with the content before it.
  private var running: (drag: any EditorDrag, before: EditorContent, selection: AnnotationID?)?
  /// The text being written. `content` always has what was typed so far.
  private var typing: Typing?
  /// The Annotation the user chose. It is not part of `content`, so undo does not change it, and
  /// the Annotation may be gone.
  private var selection: AnnotationID?
  /// The style of new Annotations.
  private var styles: NewAnnotationStyles
  /// The last arrow key that moved an Annotation, until something else changes.
  private var lastNudge: (id: AnnotationID, time: TimeInterval)?
  /// Remembers for the next Editor what the user chooses in this one.
  private let settings: AppSettings

  /// Opens the Capture of `thumbnail`, whose original pixels are in `image`, as the user left it.
  /// `settings` say with which tool and styles it starts.
  init(id: ID, image: ImageLevels, of thumbnail: Thumbnail, settings: AppSettings) {
    self.id = id
    self.settings = settings
    tool = settings.editorStartingTool
    styles = settings.editorStartingStyles(
      for: image.size, pixelsPerPoint: thumbnail.original.info.pixelsPerPoint)
    info = thumbnail.original.info
    self.thumbnail = thumbnail.id
    let edits = thumbnail.edits
    let redactionKey = edits?.redactionKey ?? RedactionKey()
    self.redactionKey = redactionKey
    renderer = EditorRenderer(
      image, pixelsPerPoint: thumbnail.original.info.pixelsPerPoint, key: redactionKey)
    let original = EditorContent(crop: CGRect(origin: .zero, size: image.size))
    self.original = original
    content = edits?.content ?? original
    images = edits?.images ?? [(original, thumbnail.original.id)]
    savedImages = thumbnail.savedImages
  }

  // MARK: Tools

  /// The part of the image to show, in pixels of the original. The crop tool shows all of it.
  public var shownArea: CGRect {
    tool.showsWholeImage ? renderer.imageBounds : content.crop
  }

  /// Changes the tool. Only the select tool keeps the selection. The crop tool starts a session,
  /// and any other one applies the crop.
  public func choose(_ tool: EditorTool) {
    if tool.canStart { settings.remember(tool) }
    change(to: tool)
  }

  private func change(to tool: EditorTool) {
    endAction()
    if tool == .crop {
      guard cropSession == nil else { return }
      cropSession = CropSession(
        from: content, previousTool: self.tool, image: renderer.imageBounds)
    } else {
      applyCrop()
    }
    self.tool = tool
    if tool != .select { selection = nil }
  }

  /// Leaves what the user is doing, one thing at a time: the typing, then the drag, then the crop,
  /// then the tool, then the selection. What was typed stays, and the crop goes back.
  public func stepBack() {
    if isTyping {
      finishTyping()
    } else if running != nil {
      cancelDrag()
    } else if isCropping {
      cancelCrop()
    } else if tool != .select {
      change(to: .select)  // Leaving a tool is not a wish to start without it next time.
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

  // MARK: The crop

  /// Whether the user is cropping, until `applyCrop` or `cancelCrop`.
  public var isCropping: Bool { cropSession != nil }
  /// Whether a drag on the image is going on.
  public var isDragging: Bool { running != nil }
  /// Where the dragged crop caught hold of the image.
  public var cropSnap: CropSnap { (running?.drag as? CropDrag)?.snap ?? CropSnap() }

  /// Keeps the crop and gives the tool from before back. The whole session is one step to undo.
  public func applyCrop() {
    guard let session = cropSession else { return }
    endAction()
    cropSession = nil
    tool = session.previousTool
    if !content.looksSame(as: session.before) { history.record(session.before) }
  }

  /// Puts the crop back as it was before the session, and gives the tool from before back.
  public func cancelCrop() {
    guard let session = cropSession else { return }
    endAction()
    cropSession = nil
    tool = session.previousTool
    content = session.before
  }

  /// What the crop tool would take hold of at `point`.
  public func cropPart(at point: CGPoint, tolerance: CGFloat) -> CropPart {
    CropPart(
      at: point, of: content.crop, isUntouched: isCropUntouched,
      point: tolerance / Self.pointerTolerance)
  }

  private var isCropUntouched: Bool { cropSession?.isUntouched(content.crop) ?? false }

  private var cropGeometry: CropGeometry {
    let image = renderer.imageBounds.size
    return CropGeometry(image: image, ratio: content.cropRatio.value(for: image))
  }

  /// Makes the crop keep the proportions of `ratio`, now and in later drags.
  public func chooseCropRatio(_ ratio: CropRatio) {
    let image = renderer.imageBounds.size
    change {
      $0.cropRatio = ratio
      $0.crop = CropGeometry(image: image, ratio: ratio.value(for: image)).fitting($0.crop)
    }
  }

  /// Turns the ratio on its side. Some ratios have no other side.
  public func swapCropRatio() {
    if let ratio = content.cropRatio.swapped { chooseCropRatio(ratio) }
  }

  /// Makes the crop the whole image again.
  public func resetCrop() {
    change(isCropTouched: false) {
      $0.crop = original.crop
      $0.cropRatio = .free
    }
  }

  /// The largest size the crop can have with its ratio, in pixels.
  public var largestCropSize: CGSize { cropGeometry.largestSize }

  /// Makes the crop exactly this wide, around the same centre. With a ratio the height follows.
  /// Returns `false`, and changes nothing, when the image has no room for it.
  @discardableResult
  public func resizeCrop(toWidth width: Int) -> Bool {
    let geometry = cropGeometry
    guard width >= 1, CGFloat(width) <= geometry.largestSize.width else { return false }
    change(isCropTouched: true) { $0.crop = geometry.resizing($0.crop, toWidth: CGFloat(width)) }
    return true
  }

  /// The same for the height.
  @discardableResult
  public func resizeCrop(toHeight height: Int) -> Bool {
    let geometry = cropGeometry
    guard height >= 1, CGFloat(height) <= geometry.largestSize.height else { return false }
    change(isCropTouched: true) { $0.crop = geometry.resizing($0.crop, toHeight: CGFloat(height)) }
    return true
  }

  /// Moves the crop, or only its right and bottom edges when `resizing`. `time`, in seconds, is
  /// when the key was pressed: keys within a second of each other are one step to undo.
  public func nudgeCrop(by distance: CGVector, resizing: Bool = false, at time: TimeInterval) {
    guard isCropping else { return }
    cancelDrag()
    let geometry = cropGeometry
    var new = content
    new.crop =
      resizing ? geometry.resizing(new.crop, by: distance) : geometry.moving(new.crop, by: distance)
    guard new != content else { return }
    cropSession?.recordNudge(content, at: time)
    content = new
  }

  /// Makes one change that the user can undo. `isTouched` is what it makes of the crop, or `nil`
  /// when that stays as it is.
  private func change(isCropTouched isTouched: Bool?, _ body: (inout EditorContent) -> Void) {
    endAction()
    var new = content
    body(&new)
    guard new != content else { return }
    record(content, isCropTouched: isTouched)
    content = new
  }

  /// Remembers `content` as it was before a change, in the session when there is one.
  private func record(_ content: EditorContent, isCropTouched: Bool? = nil) {
    lastNudge = nil
    if cropSession != nil {
      cropSession?.record(content, isTouched: isCropTouched)
    } else {
      history.record(content)
    }
  }

  // MARK: The selection

  /// The Annotation the user chose, or `nil`.
  public var selectedAnnotation: (any Annotation)? {
    typing?.text ?? content.annotation(selection).flatMap { content.shows($0) ? $0 : nil }
  }

  /// What the pointer would take hold of at `point`, or `nil` when it is no Annotation.
  public func annotationPart(at point: CGPoint, tolerance: CGFloat) -> AnnotationPart? {
    guard tool == .select || tool.movesSelected,
      let hit = content.hit(
        at: point, tolerance: tolerance, selected: selectedAnnotation, onlySelected: tool != .select
      )
    else { return nil }
    return hit.handle.map { .handle($0.kind) } ?? .body
  }

  /// Selects the topmost Annotation at `point`, whatever the tool. Returns whether there is one.
  public func select(at point: CGPoint, tolerance: CGFloat) -> Bool {
    guard !isCropping else { return false }
    endAction()
    guard let hit = content.annotation(at: point, tolerance: tolerance) else { return false }
    selection = hit.id
    return true
  }

  /// Puts a copy of the selected Annotation beside it, and selects the copy.
  public func duplicateSelection() {
    endAction()
    guard let selected = selectedAnnotation else { return }
    let copy = selected.copy(offsetBy: (12 * info.pixelsPerPoint).rounded(), in: content.crop)
    change { $0.annotations.append(copy) }
    selection = copy.id
  }

  /// Whether the selected Annotation lies on all others, or below all of them.
  public var isSelectionInFront: Bool { content.annotations.last?.id == selectedAnnotation?.id }
  /// The same for the bottom.
  public var isSelectionAtBack: Bool { content.annotations.first?.id == selectedAnnotation?.id }

  /// Puts the selected Annotation on all others.
  public func bringSelectionToFront() {
    moveSelection { $0.append($1) }
  }

  /// Puts the selected Annotation below all others.
  public func sendSelectionToBack() {
    moveSelection { $0.insert($1, at: 0) }
  }

  private func moveSelection(_ insert: (inout [any Annotation], any Annotation) -> Void) {
    endAction()
    guard let selected = selectedAnnotation else { return }
    change {
      $0.annotations.removeAll { $0.id == selected.id }
      insert(&$0.annotations, selected)
    }
  }

  /// Moves the selected Annotation by an arrow key. `time`, in seconds, is when it was pressed: keys
  /// within a second of each other are one step to undo.
  public func nudgeSelection(by distance: CGVector, at time: TimeInterval) {
    guard !isCropping, !isTyping, running == nil, var selected = selectedAnnotation else { return }
    selected.move(by: distance, keepingMiddleIn: content.crop)
    var new = content
    new.replace(with: selected)
    guard new != content else { return }
    let isNext = lastNudge.map { $0.id == selected.id && time - $0.time <= Self.nudgePause }
    if isNext != true { record(content) }
    lastNudge = (selected.id, time)
    content = new
  }

  /// Deletes the selected Annotation.
  public func deleteSelection() {
    guard let selected = selectedAnnotation?.id else { return }
    change { $0.annotations.removeAll { $0.id == selected } }
  }

  // MARK: Style

  /// What the user can change about the selected Annotation, or else about the next one.
  public var styleControls: StyleControls {
    guard let kind = styledKind else { return .none }
    var controls = kind.controls
    controls.sizes?.options = styles.sizes(of: kind)
    return controls
  }

  /// The name of the size that is chosen now, such as "Medium" or "18 pt". A size from a drag of a
  /// handle may have none.
  public var sizeTitle: String? {
    guard let sizes = styleControls.sizes else { return nil }
    if sizes.isText { return styles.scale.pointTitle(style.thickness) }
    return sizes.options.first { $0.value == style.thickness }?.title
  }

  /// The style of the selected Annotation, or else of the next one.
  public var style: AnnotationStyle { selectedAnnotation?.style ?? styles[tool.kind] }

  /// Changes the style of the selected Annotation, as one step to undo, and of the next ones.
  public func restyle(_ body: (inout AnnotationStyle) -> Void) {
    cancelDrag()
    guard let kind = styledKind else { return }
    let old = styles[kind]
    var new = old
    body(&new)
    styles[kind] = new
    settings.remember(new, insteadOf: old, of: kind, scale: styles.scale)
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
    if content != typing.before { record(typing.before) }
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
      selected: selectedAnnotation, style: styles[tool.kind], levels: renderer.levels,
      isCropUntouched: isCropUntouched)
    guard let drag = tool.makeDrag(press) else {
      selection = nil
      return false
    }
    running = (drag, content, selection)
    selection = drag.selection
    self.drag(to: point)  // A click alone can place something, such as a Counter.
    return true
  }

  /// Follows the pointer to `point`, with the keys held now.
  public func drag(to point: CGPoint, with modifiers: DragModifiers = []) {
    guard let new = running?.drag.content(at: point, with: modifiers) else { return }
    if new != content { content = new }
    // ⌥ moves a copy, and the user can press and release it on the way.
    if let held = running?.drag.selection, held != selection { selection = held }
  }

  /// Ends the drag. All of it is one step to undo.
  public func release() {
    guard let running else { return }
    self.running = nil
    if content != running.before { record(running.before, isCropTouched: true) }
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
    change(isCropTouched: nil, body)
  }

  /// Whether there is a change to undo. While cropping, only those of the session count.
  public var canUndo: Bool { cropSession?.canUndo ?? (isTyping || !history.earlier.isEmpty) }
  /// Whether there is a change to redo. New text takes its place, as any other change does.
  public var canRedo: Bool {
    if let cropSession { return cropSession.canRedo }
    return !history.later.isEmpty && (typing.map { $0.before == content } ?? true)
  }

  /// Takes the last change back. During a drag or while typing, takes back only that.
  public func undo() {
    lastNudge = nil
    guard running == nil else { return cancelDrag() }
    if let typing {
      finishTyping()
      if content == typing.before { return }
    }
    if cropSession != nil {
      if let previous = cropSession?.undo(from: content) { content = previous }
    } else if let previous = history.undo(from: content) {
      content = previous
    }
  }

  /// Makes the last undone change again.
  public func redo() {
    guard canRedo else { return }
    lastNudge = nil
    endAction()
    if cropSession != nil {
      if let next = cropSession?.redo(from: content) { content = next }
    } else if let next = history.redo(from: content) {
      content = next
    }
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
    return EditorSnapshot(content: content, renderer: renderer, info: info, imageID: id)
  }

  /// What opens the same Annotations again after this Editor closed.
  var edits: EditedCapture {
    EditedCapture(content: content, images: images, redactionKey: redactionKey)
  }
}
