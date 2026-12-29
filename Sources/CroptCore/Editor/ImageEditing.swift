import CoreGraphics
import Foundation
import Observation

/// Changes one image with the tools: its Annotations, their styles, the selection, the typing and
/// the crop.
///
/// It needs neither a Capture nor a window. The window shows `content` through `renderer` and
/// reports the pointer with `press`, `drag` and `release`. A subclass keeps the steps to undo,
/// because one step may be about more than this image.
@MainActor
@Observable
public class ImageEditing {
  /// How far the pointer may miss what it takes hold of, in points on screen.
  public nonisolated static let pointerTolerance: CGFloat = 7
  /// The same for the handles of the selected Annotation.
  nonisolated static let handleReach: CGFloat = 10
  /// How long after an arrow key the next one belongs to the same step to undo, in seconds.
  private nonisolated static let nudgePause: TimeInterval = 1

  /// The image as it is now. It can be drawn anywhere, also when this is gone.
  public private(set) var image: AnnotatedImage
  /// Draws the image.
  public let renderer: EditorRenderer
  /// The crop and the Annotations as they are now.
  public private(set) var content: EditorContent {
    get { image.content }
    set {
      image.content = newValue
      didChange()
    }
  }
  /// What a drag on the image does.
  public private(set) var tool: EditorTool {
    didSet { if tool != oldValue { didChange() } }
  }
  /// Whether the user types into the image. Then letters do not choose tools.
  public var isTyping: Bool { typing != nil }

  /// The crop being made, while the crop tool is chosen.
  private var cropSession: CropSession?
  /// The drag in progress, with the content before it.
  private var running: (drag: any EditorDrag, before: EditorContent, selection: AnnotationID?)?
  /// The text being written. `content` always has what was typed so far.
  private var typing: Typing? {
    didSet { didChange() }
  }
  /// The Annotation the user chose. It is not part of `content`, so undo does not change it, and
  /// the Annotation may be gone.
  private var selection: AnnotationID? {
    didSet { if selection != oldValue { didChange() } }
  }
  /// The style of new Annotations.
  private var styles: NewAnnotationStyles
  /// The last arrow key that moved an Annotation, until something else changes.
  private var lastNudge: (id: AnnotationID, time: TimeInterval)?
  /// Remembers for the next time what the user chooses in this one.
  private let settings: AppSettings

  /// Whether the next Editor opens with the tool that the user chooses here.
  private let remembersTool: Bool

  /// Starts with `image` as it is. `settings` say with which styles, and also with which tool when
  /// there is no `startingWith`.
  init(_ image: AnnotatedImage, settings: AppSettings, startingWith tool: EditorTool? = nil) {
    self.image = image
    self.settings = settings
    renderer = image.renderer
    self.tool = tool ?? settings.editorStartingTool
    remembersTool = tool == nil
    styles = settings.editorStartingStyles(
      for: image.renderer.imageBounds.size, pixelsPerPoint: image.pixelsPerPoint)
  }

  /// Called after each step the user can undo, with the content before it.
  func recordStep(from before: EditorContent) {}

  /// Called whenever `content`, the tool, the selected Annotation or the typing may have changed.
  func didChange() {}

  /// Called after the user finished a text, also one that was not kept.
  func typingEnded() {}

  /// The tools that a key can choose.
  var tools: [EditorTool] { EditorTool.all }

  /// The topmost Annotation at `point`, or `nil`.
  func topmost(at point: CGPoint, tolerance: CGFloat) -> (any Annotation)? {
    content.annotation(at: point, tolerance: tolerance)
  }

  /// Makes new Annotations fit something of another size.
  func fit(_ scale: MarkScale) {
    // What the user chose here is in the settings too.
    if scale.unit != styles.scale.unit { styles = settings.startingStyles(at: scale) }
  }

  // MARK: Tools

  /// The part of the image to show, in pixels of the original. The crop tool shows all of it.
  public var shownArea: CGRect {
    tool.showsWholeImage ? renderer.imageBounds : content.crop
  }

  /// Changes the tool. Only the select tool keeps the selection. The crop tool starts a session,
  /// and any other one applies the crop.
  public func choose(_ tool: EditorTool) {
    if remembersTool, tool.canStart { settings.remember(tool) }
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
      let tool = tools.first(where: { String($0.key) == key.lowercased() })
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
    if !content.looksSame(as: session.before) { recordStep(from: session.before) }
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
    let image = renderer.imageBounds
    change(isCropTouched: false) {
      $0.crop = image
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
      recordStep(from: content)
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
        at: point, tolerance: tolerance, selected: selectedAnnotation,
        onlySelected: tool != .select,
        topmost: topmost(at: point, tolerance: tolerance))
    else { return nil }
    return hit.handle.map { .handle($0.kind) } ?? .body
  }

  /// Selects the topmost Annotation at `point`, whatever the tool. Returns whether there is one.
  public func select(at point: CGPoint, tolerance: CGFloat) -> Bool {
    guard !isCropping else { return false }
    endAction()
    guard let hit = topmost(at: point, tolerance: tolerance) else { return false }
    selection = hit.id
    return true
  }

  /// Selects the Annotation with this `id`, if there is one.
  func select(_ id: AnnotationID) {
    endAction()
    if content.annotation(id) != nil { selection = id }
  }

  /// Selects no Annotation, unless the user is typing in it or drags it.
  func deselect() {
    if running == nil, typing == nil { selection = nil }
  }

  /// Puts a copy of the selected Annotation beside it, and selects the copy.
  public func duplicateSelection() {
    endAction()
    guard let selected = selectedAnnotation else { return }
    let copy = selected.copy(offsetBy: (12 * image.pixelsPerPoint).rounded(), in: content.crop)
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
    edit(topmost(at: point, tolerance: tolerance))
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
    typingEnded()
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
      isCropUntouched: isCropUntouched, topmost: topmost(at: point, tolerance: tolerance))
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
  func cancelDrag() {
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

  // MARK: Undoing what is not finished

  /// Whether there is a change to undo in what the user is in the middle of, or `nil` when the
  /// recorded steps decide. While cropping, only the changes of the session count.
  var canUndoUnfinished: Bool? { cropSession?.canUndo ?? (isTyping ? true : nil) }

  /// The same for redo. New text takes its place, as any other change does.
  var canRedoUnfinished: Bool? {
    if let cropSession { return cropSession.canRedo }
    return typing.flatMap { $0.before == content ? nil : false }
  }

  /// Takes back a drag, what was typed, or a change of the crop session. Returns `false` when there
  /// is none of these, so the last recorded step is next.
  func undoUnfinished() -> Bool {
    lastNudge = nil
    if running != nil {
      cancelDrag()
      return true
    }
    if let typing {
      finishTyping()
      if content == typing.before { return true }
    }
    guard cropSession != nil else { return false }
    if let previous = cropSession?.undo(from: content) { content = previous }
    return true
  }

  /// Makes the last undone change of the crop session again. Returns `false` without a session, so
  /// the recorded steps are next.
  func redoUnfinished() -> Bool {
    lastNudge = nil
    endAction()
    guard cropSession != nil else { return false }
    if let next = cropSession?.redo(from: content) { content = next }
    return true
  }

  /// Goes to a version that was recorded.
  func show(_ version: EditorContent) {
    content = version
  }
}
