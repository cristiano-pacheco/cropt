import CoreGraphics
import Foundation
import Observation

/// Something the user can do with the whole Board.
public enum BoardAction: Equatable, Sendable {
  /// Let the user choose image files, and put them on the Board.
  case add
  /// Put the image on the clipboard on the Board. Only this reads the clipboard.
  case paste
  /// Put all of the Board on the clipboard, as one image.
  case copy
  /// Write all of the Board to a new file in the user's folder, as one image.
  case save
}

/// The Board: several images that the user arranges into one Export.
///
/// The window shows `scene`, and reports the pointer with `press`, `drag` and `release`, in points of
/// the Board. `AppController` handles what comes in and what leaves. The Board is only in memory, and
/// lives as long as Cropt does, also while its window is closed.
@MainActor
@Observable
public final class Board {

  /// Everything on the Board as it is now. `change` changes it, as one step to undo.
  public private(set) var content = BoardContent() {
    didSet {
      updateSummary()
      rememberLayout()
      followWithTools()
    }
  }
  /// The images the user chose. They are not part of `content`, so undo does not change them.
  public private(set) var selection: Set<BoardImage.ID> = [] {
    didSet {
      // The user has either images or an Annotation, so each key and button means one thing.
      if !selection.isEmpty {
        isChoosingImages = true
        defer { isChoosingImages = false }
        if tools.tool != .select { tools.choose(.select) }
        tools.deselect()
      }
      updateSummary()
    }
  }
  /// What the bars of the window show.
  public private(set) var summary = BoardSummary()
  /// Draws and changes the Annotations. Their bars and the typing use it directly.
  public let tools: BoardTools
  /// The Annotations before what the tools are in the middle of, such as a drag or the typing.
  private var annotationsBefore: [BoardAnnotation]?
  private var isChoosingImages = false
  /// The crop of the chosen image, while the user makes it. The window then shows all of that image
  /// and gives it the pointer and the keys. The rest of the Board waits.
  public private(set) var crop: BoardCrop? {
    didSet { updateSummary() }
  }
  /// Whether the Board is taking over what the tools changed.
  private var isAdopting = false
  /// The only history of the Board. What changes an image or an Annotation records here too, with
  /// `recordStep`.
  private var history = EditHistory<BoardContent>()
  /// The drag in progress.
  private var running: BoardDrag?
  /// Images that arrived during a drag. They come in after it.
  private var waiting: [ImportedImage] = []
  /// The images that a key moved or resized last, until something else changes.
  private var lastNudge: Nudge?

  private struct Nudge {
    let ids: Set<BoardImage.ID>
    let isResize: Bool
    let time: TimeInterval
  }

  /// What part of it the window shows. It has no part in the Export.
  public internal(set) var viewport = BoardViewport()
  /// How many images are being read.
  public internal(set) var arrivingImages = 0
  /// The copy or save that is running, or `nil`.
  public internal(set) var runningAction: BoardAction?
  /// The copy or save that just worked, for a moment.
  public internal(set) var confirmed: BoardAction?

  /// What was exported, or was about to be, and the ID of its flat image.
  @ObservationIgnored private var versions: [(scene: BoardScene, id: Export.ID)] = []
  /// The same for every Export of the Board, so it counts as one thing.
  let captureID = CaptureInfo.ID()

  private let settings: AppSettings

  /// Starts empty, with the layout that the user chose last, also before Cropt was opened again.
  init(settings: AppSettings) {
    self.settings = settings
    tools = BoardTools(settings: settings)
    var start = BoardContent()
    start.layout = settings[.boardLayout]
    start.tidyLayout = settings[.boardTidyLayout]
    content = start
    tools.board = self
    followWithTools()
    updateSummary()
  }

  /// Keeps what new images follow for the next start. Undo changes it too, because new images then
  /// follow the earlier choice.
  private func rememberLayout() {
    if settings[.boardLayout] != content.layout { settings[.boardLayout] = content.layout }
    if settings[.boardTidyLayout] != content.tidyLayout {
      settings[.boardTidyLayout] = content.tidyLayout
    }
  }

  /// What the Board looks like, for the window. The Export uses the same.
  public var scene: BoardScene { BoardScene(content) }

  /// Tells the flat image of what is here now from others, or `nil` when nobody started to export
  /// it. It compares the scenes, so no change has to report itself, and undoing one counts too.
  var imageID: Export.ID? {
    // The user would lose the crop they are making.
    if crop?.changesImage == true { return nil }
    let scene = scene
    return versions.first { $0.scene == scene }?.id
  }

  /// What the Board shows now, ready to be exported even if the user goes on.
  func makeSnapshot(at time: Date) -> BoardSnapshot {
    let scene = scene
    let id = imageID ?? Export.ID()
    if imageID == nil { versions.append((scene, id)) }
    return BoardSnapshot(
      renderer: BoardRenderer(scene: scene),
      info: CaptureInfo(id: captureID, takenAt: time, pixelsPerPoint: scene.pixelsPerPoint),
      imageID: id)
  }

  private func updateSummary() {
    let new = BoardSummary(
      content, selection: selection, annotation: tools.selectedAnnotation?.id,
      isCropping: crop != nil)
    if new != summary { summary = new }
  }

  // MARK: Changes

  /// Makes one change that the user can undo. During a drag it does nothing.
  func change(_ body: (inout BoardContent) -> Void) {
    guard !isBusy else { return }
    tools.finishTyping()
    var new = content
    body(&new)
    guard !new.isSame(as: content) else { return }
    recordStep(from: content)
    show(new)
  }

  /// Remembers `before` as one step to undo, for whoever changes `content` in more than one go.
  func recordStep(from before: BoardContent) {
    lastNudge = nil
    annotationsBefore = nil
    history.record(before)
  }

  private func show(_ version: BoardContent) {
    annotationsBefore = nil
    content = version
    selection.formIntersection(version.images.map(\.id))
    // What the crop took away again shows no handles.
    let selected = tools.selectedAnnotation?.id
    if version.annotations.contains(where: { $0.isCut && $0.annotation.id == selected }) {
      tools.deselect()
    }
    followContent()
  }

  /// Puts new images on the Board.
  func add(_ images: [ImportedImage]) {
    // Nobody wants to be stopped in the middle of a word.
    guard !isBusy, !tools.isTyping else { return waiting += images }
    guard !images.isEmpty else { return }
    change { BoardPlacement.add(images.map(BoardImage.init), to: &$0) }
    selection = []
    // The user wants to see what came in, wherever they were looking.
    zoom(.fit)
  }

  /// Arranges all images in `layout`, and also the ones that come later.
  public func choose(_ layout: BoardLayout) {
    applyCrop()
    // Nothing moves, so there would be nothing to see when it is undone.
    guard !content.images.isEmpty else { return BoardPlacement.choose(layout, in: &content) }
    change { BoardPlacement.choose(layout, in: &$0) }
  }

  /// Puts `background` beneath all images.
  public func setBackground(_ background: BoardBackground) {
    applyCrop()
    change { $0.background = background }
  }

  /// Takes every image away, without a question because undo brings them back. The layout and the
  /// background stay for the next story.
  public func clear() {
    tools.choose(.select)
    change { BoardPlacement.remove(Set($0.images.map(\.id)), from: &$0) }
  }

  // MARK: The crop

  /// Lets the user crop the chosen image, when it is the only one. All of it comes back meanwhile.
  public func startCrop() {
    guard !isBusy, let image = onlySelected else { return }
    lastNudge = nil
    crop = BoardCrop(image, in: content, board: self, settings: settings)
    if !isPageInWindow { followContent() }
  }

  /// Keeps the crop that the user is making, if there is one.
  public func applyCrop() { crop?.applyCrop() }

  /// Takes over what `crop` became. A cancelled one is as it was before.
  func cropEnded(_ crop: BoardCrop) {
    guard crop === self.crop else { return }
    self.crop = nil
    if crop.changesImage {
      change {
        BoardPlacement.crop(
          crop.imageID, to: crop.content.crop, ratio: crop.content.cropRatio, in: &$0)
      }
    } else {
      followContent()
    }
    // Not at once: a double-click may have ended it, and nothing should move under the pointer.
    typingEnded()
  }

  // MARK: Undo

  /// Whether nothing is on it or on its way, and nothing can come back with undo or redo.
  var isUntouched: Bool {
    content.images.isEmpty && arrivingImages == 0 && !canUndo && !canRedo
  }

  /// Whether there is a change to undo.
  public var canUndo: Bool {
    crop?.canUndoUnfinished ?? tools.canUndoUnfinished ?? !history.earlier.isEmpty
  }
  /// Whether there is a change to redo.
  public var canRedo: Bool {
    crop?.canRedoUnfinished ?? tools.canRedoUnfinished ?? !history.later.isEmpty
  }

  /// Takes the last change back. During a drag, a crop or while typing, takes back only that.
  public func undo() {
    lastNudge = nil
    if crop?.undoUnfinished() == true { return }
    if running != nil { return cancelDrag() }
    if tools.undoUnfinished() { return }
    if let previous = history.undo(from: content) { show(previous) }
  }

  /// Makes the last undone change again.
  public func redo() {
    lastNudge = nil
    if crop?.redoUnfinished() == true { return }
    guard canRedo, !isBusy, !tools.redoUnfinished(), let next = history.redo(from: content) else {
      return
    }
    show(next)
  }

  // MARK: The selection

  /// The topmost image at `point`, or `nil`.
  public func image(at point: CGPoint) -> BoardImage.ID? { content.image(at: point)?.id }

  /// Chooses only this image.
  public func select(_ id: BoardImage.ID) {
    if !isBusy, content.images.contains(where: { $0.id == id }) { selection = [id] }
  }

  /// Chooses every image.
  public func selectAll() {
    if !isBusy { selection = Set(content.images.map(\.id)) }
  }

  /// Chooses the image after the chosen ones in reading order, or before them. Without a pointer
  /// this is the way to reach each image.
  public func selectNext(forward: Bool) {
    let order = content.readingOrder
    guard !isBusy, !order.isEmpty else { return }
    let chosen = order.indices.filter { selection.contains(order[$0]) }
    let index =
      forward
      ? chosen.last.map { min($0 + 1, order.count - 1) } ?? 0
      : chosen.first.map { max($0 - 1, 0) } ?? order.count - 1
    selection = [order[index]]
  }

  /// Leaves what the user is doing, one thing at a time: the typing, then the drag, then the crop,
  /// then the tool, then the selection.
  public func stepBack() {
    if let crop {
      crop.stepBack()
    } else if running != nil {
      cancelDrag()
    } else if selection.isEmpty {
      tools.stepBack()
      addWaiting()
    } else {
      selection = []
    }
  }

  /// Deletes the chosen images, with their Annotations, or the chosen Annotation.
  public func deleteSelection() {
    if hasAnnotation { return tools.deleteSelection() }
    change { BoardPlacement.remove(selection, from: &$0) }
  }

  /// Puts a copy of each chosen image after it, or beside it in Free, and chooses the copies. A copy
  /// of the chosen Annotation goes beside it.
  public func duplicateSelection() {
    if hasAnnotation { return tools.duplicateSelection() }
    guard !isBusy, !selection.isEmpty else { return }
    var copies: Set<BoardImage.ID> = []
    change { copies = BoardPlacement.duplicate(selection, in: &$0) }
    selection = copies
  }

  /// Puts the chosen images on all others. Only in Free, because in rows nothing overlaps. The chosen
  /// Annotation goes on the others of its image.
  public func bringSelectionToFront() {
    if hasAnnotation { return tools.bringSelectionToFront() }
    stack { chosen, others in others + chosen }
  }

  /// The same for the bottom.
  public func sendSelectionToBack() {
    if hasAnnotation { return tools.sendSelectionToBack() }
    stack { chosen, others in chosen + others }
  }

  private func stack(_ join: ([BoardImage], [BoardImage]) -> [BoardImage]) {
    guard summary.canStack else { return }
    change { content in
      content.images = join(
        content.images.filter { selection.contains($0.id) },
        content.images.filter { !selection.contains($0.id) })
    }
  }

  /// Moves the chosen images by an arrow key: by `distance` in Free, and by one place in a tidy
  /// layout. `time`, in seconds, is when it was pressed: keys within a second of each other are one
  /// step to undo.
  public func nudgeSelection(by distance: CGVector, at time: TimeInterval) {
    if hasAnnotation {
      let scale = BoardSurface.pixelsPerPoint
      return tools.nudgeSelection(
        by: CGVector(dx: distance.dx * scale, dy: distance.dy * scale), at: time)
    }
    guard !isBusy, !selection.isEmpty else { return }
    var new = content
    if content.layout.isTidy {
      BoardPlacement.step(selection, by: distance, in: &new)
    } else {
      BoardPlacement.move(framesOfSelection, by: distance, in: &new)
    }
    nudge(to: new, isResize: false, at: time)
  }

  /// Makes the chosen image wider by `distance`, or narrower when it is negative, for somebody
  /// without a pointer. `time` is as for `nudgeSelection`.
  public func resizeSelection(by distance: CGFloat, at time: TimeInterval) {
    guard !isBusy, let image = onlySelected else { return }
    var new = content
    // On the diagonal, so exactly this much is added.
    let natural = image.naturalSize
    let corner = CGPoint(
      x: image.frame.maxX + distance,
      y: image.frame.maxY + distance * natural.height / natural.width)
    _ = BoardPlacement.resize(
      image.id, from: image.frame, corner: .bottomRight, to: corner, in: &new)
    BoardPlacement.layOut(&new)
    nudge(to: new, isResize: true, at: time)
  }

  private func nudge(to new: BoardContent, isResize: Bool, at time: TimeInterval) {
    guard !new.isSame(as: content) else { return }
    let isNext = lastNudge.map {
      $0.ids == selection && $0.isResize == isResize && time - $0.time <= Nudging.pause
    }
    if isNext != true { recordStep(from: content) }
    lastNudge = Nudge(ids: selection, isResize: isResize, time: time)
    content = new
    // It would look as if nothing moved if the page came back to the middle each time.
    if !isPageInWindow { followContent() }
  }

  /// The chosen image, when it is the only one.
  private var onlySelected: BoardImage? {
    guard selection.count == 1 else { return nil }
    return content.images.first { selection.contains($0.id) }
  }

  private var framesOfSelection: [BoardImage.ID: CGRect] {
    Dictionary(
      uniqueKeysWithValues: content.images.filter { selection.contains($0.id) }
        .map { ($0.id, $0.frame) })
  }

  // MARK: The pointer
  // All points are in points of the Board.

  /// Whether the user holds something, or draws an area to choose images.
  public var isDragging: Bool {
    running?.isMoving == true || tools.isDragging || crop?.isDragging == true
  }
  /// Whether the pointer holds something, also when it has not moved yet, or the user crops.
  private var isBusy: Bool { running != nil || tools.isDragging || crop != nil }
  /// The images that follow the pointer over a tidy layout, and where each one is. Their frames in
  /// `scene` are the places where they will land.
  public var lifted: [BoardImage.ID: CGRect] { running?.lifted ?? [:] }
  /// The images that follow the pointer in Free.
  public var held: Set<BoardImage.ID> { running?.held ?? [] }
  /// The image that the pointer resizes.
  public var resized: BoardImage.ID? { running?.resized }
  /// What the image in the hand has caught hold of.
  public var snap: BoardSnap { running?.snap ?? BoardSnap() }
  /// The area that the user draws to choose the images it touches.
  public var marquee: CGRect? { running?.marquee }

  /// The corners from which the chosen image can be resized. In rows only the one that is free to go
  /// somewhere: the rows hold the others. While images move they would only be in the way.
  public var corners: [BoxHandle] {
    guard crop == nil, onlySelected != nil, held.isEmpty, lifted.isEmpty else { return [] }
    return content.layout.isTidy
      ? [.bottomRight] : [.topLeft, .topRight, .bottomRight, .bottomLeft]
  }

  /// The corner of the chosen image that a press at `point` takes hold of, or `nil`.
  public func corner(at point: CGPoint, zoom: CGFloat) -> BoxHandle? {
    guard let frame = onlySelected?.frame else { return nil }
    // On a small image the corners leave its middle free, to move it.
    let inside = min(Self.cornerReach / zoom, min(frame.width, frame.height) / 3)
    let reach = frame.contains(point) ? inside : Self.cornerReach / zoom
    return corners.map { corner in
      let place = corner.position(on: frame)
      return (corner, distance: hypot(place.x - point.x, place.y - point.y))
    }
    .filter { $0.distance <= reach }.min { $0.distance < $1.distance }?.0
  }

  /// How near to a corner a press takes hold of it, in points on screen.
  private static let cornerReach: CGFloat = 11

  /// Starts a click or a drag. With `extending`, it adds to the selection or takes away from it.
  /// `zoom` is how many points on screen one of the Board has now.
  public func press(at point: CGPoint, zoom: CGFloat, extending: Bool = false) {
    applyCrop()
    cancelDrag()
    lastNudge = nil
    if pressTools(at: point, zoom: zoom) { return }
    let before = selection
    if let corner = corner(at: point, zoom: zoom), let image = onlySelected {
      running = BoardDrag(
        .resize(image.id, start: image.frame, corner: corner), from: point, content: content,
        selection: before)
      return
    }
    guard let image = image(at: point) else {
      if !extending { selection = [] }
      running = BoardDrag(
        .select(before: selection), from: point, content: content, selection: before)
      return
    }
    if extending {
      if selection.remove(image) != nil { return }
      selection.insert(image)
    } else if !selection.contains(image) {
      selection = [image]
    }
    running = BoardDrag(
      .move(start: framesOfSelection, clicked: extending ? nil : image), from: point,
      content: content, selection: before)
  }

  /// Follows the pointer to `point`. `zoom` is as for `press`, and `visible` the part of the Board
  /// that the window shows. A snap to something outside it would look like a fault. Without `snaps`
  /// nothing snaps. The tools follow `modifiers`. Returns whether other images made room or the image caught hold of something.
  @discardableResult
  public func drag(
    to point: CGPoint, zoom: CGFloat, visible: CGRect = .infinite, snaps: Bool = true,
    with modifiers: DragModifiers = []
  ) -> Bool {
    if tools.isDragging {
      tools.drag(to: point.applying(BoardSurface.fromBoard), with: modifiers)
      return false
    }
    guard var drag = running, drag.follow(point, zoom: zoom) else { return false }
    defer { running = drag }
    switch drag.kind {
    case .select(let before):
      guard let area = drag.marquee else { return false }
      let new = before.union(content.images.filter { $0.frame.intersects(area) }.map(\.id))
      if new != selection { selection = new }
      return false
    case .move(let start, _) where content.layout.isTidy:
      guard drag.isWorthMoving(zoom: zoom) else { return false }
      var new = content
      let madeRoom = BoardPlacement.move(
        Set(start.keys), to: point, slop: 10 / zoom, in: &new)
      guard madeRoom else { return false }
      drag.lastMove = point
      content = new
      return true
    case .move(let start, _):
      return hold { new in
        BoardPlacement.move(
          start, by: drag.distance,
          snapping: snaps ? snapping(Set(start.keys), zoom: zoom, visible: visible) : .off,
          in: &new)
      }
    case .resize(let id, let start, let corner):
      // From the middle of the corner, wherever the pointer took hold of it.
      let place = corner.position(on: start)
      return hold { new in
        BoardPlacement.resize(
          id, from: start, corner: corner,
          to: CGPoint(x: place.x + drag.distance.dx, y: place.y + drag.distance.dy),
          snapping: snaps ? snapping([id], zoom: zoom, visible: visible) : .off, in: &new)
      }
    }

    func hold(_ change: (inout BoardContent) -> BoardSnap) -> Bool {
      var new = content
      let snap = change(&new)
      content = new
      defer { drag.snap = snap }
      return snap.isNewHold(after: drag.snap)
    }
  }

  private func snapping(
    _ held: Set<BoardImage.ID>, zoom: CGFloat, visible: CGRect
  ) -> BoardSnapping {
    BoardSnapping(
      to: content.images.filter { !held.contains($0.id) && $0.frame.intersects(visible) }
        .map(\.frame), zoom: zoom)
  }

  /// Ends the click or the drag. All of a drag is one step to undo.
  public func release() {
    if tools.isDragging {
      tools.release()
      if !tools.isTyping { annotationsBefore = nil }
      return addWaiting()
    }
    guard let drag = running else { return }
    running = nil
    switch drag.kind {
    case .select: break
    case .move, .resize:
      if drag.isMoving {
        // Only now, or the images would change their size under the pointer.
        var new = content
        BoardPlacement.layOut(&new)
        if new.isSame(as: drag.before) {
          show(drag.before)
        } else {
          recordStep(from: drag.before)
          show(new)
        }
      } else if case .move(_, let clicked?) = drag.kind {
        // A click on one of several chosen images chooses only that one.
        selection = [clicked]
      }
    }
    addWaiting()
  }

  /// Ends the drag and puts everything back as it was before.
  func cancelDrag() {
    tools.cancelDrag()
    guard let drag = running else { return }
    running = nil
    if drag.isMoving {
      content = drag.before
      selection = drag.selection
    }
    addWaiting()
  }

  private func addWaiting() {
    guard !waiting.isEmpty, !isBusy, !tools.isTyping else { return }
    let images = waiting
    waiting = []
    add(images)
  }

  // MARK: The tools
  // They change the Annotations on `BoardSurface`. The Board keeps them with their owners.

  private var hasAnnotation: Bool { selection.isEmpty && tools.selectedAnnotation != nil }

  /// How far the pointer may miss an Annotation, in pixels of `BoardSurface`.
  private func tolerance(zoom: CGFloat) -> CGFloat {
    ImageEditing.pointerTolerance / zoom * BoardSurface.pixelsPerPoint
  }

  /// What a press at `point` would take hold of, or `nil` when it is no Annotation.
  public func annotationPart(at point: CGPoint, zoom: CGFloat) -> AnnotationPart? {
    guard corner(at: point, zoom: zoom) == nil else { return nil }
    return tools.annotationPart(
      at: point.applying(BoardSurface.fromBoard), tolerance: tolerance(zoom: zoom))
  }

  /// Selects the topmost Annotation at `point`, whatever the tool. Returns whether there is one.
  public func selectAnnotation(at point: CGPoint, zoom: CGFloat) -> Bool {
    tools.select(at: point.applying(BoardSurface.fromBoard), tolerance: tolerance(zoom: zoom))
  }

  /// The selected Annotation as it is drawn, in the measures of its owner, and the way from there to
  /// the Board. Handles and the insertion point go by it and not by `BoardSurface`: macOS spaces
  /// letters differently at each size, so there a long text would end somewhere else.
  public var selectedAnnotation: (annotation: any Annotation, toBoard: CGAffineTransform)? {
    tools.selectedAnnotation.map {
      content.inOwnMeasures($0.id) ?? ($0, BoardSurface.toBoard)
    }
  }

  /// The text being written, in the same measures.
  public var typingField: TypingField? {
    guard tools.isTyping else { return nil }
    return (selectedAnnotation?.annotation as? TextAnnotation).map(TypingField.init)
  }

  /// Selects this Annotation, for somebody without a pointer.
  public func selectAnnotation(_ id: AnnotationID) {
    if !isBusy { tools.select(id) }
  }

  /// Starts typing in the text at `point`. Returns `false` when something else is there.
  public func editText(at point: CGPoint, zoom: CGFloat) -> Bool {
    tools.editText(at: point.applying(BoardSurface.fromBoard), tolerance: tolerance(zoom: zoom))
  }

  /// Gives a press to the tools. Returns `false` when it is about the images.
  private func pressTools(at point: CGPoint, zoom: CGFloat) -> Bool {
    let isOnAnnotation = annotationPart(at: point, zoom: zoom) != nil
    if tools.tool == .select, !isOnAnnotation {
      tools.finishTyping()
      tools.deselect()
      return false
    }
    // An empty Board shows no tools, although one may be chosen.
    guard !content.images.isEmpty else { return false }
    _ = tools.press(
      at: point.applying(BoardSurface.fromBoard), tolerance: tolerance(zoom: zoom))
    return true
  }

  /// Takes over what the tools changed: Annotations, the tool, the selected one or the typing.
  func toolsChanged() {
    let isUnfinished = tools.isDragging || tools.isTyping
    if isUnfinished, annotationsBefore == nil { annotationsBefore = content.annotations }
    let surface = tools.content.annotations
    // Only when it is done, it is clear where a new one lies.
    var finished: Set<AnnotationID> = []
    if !isUnfinished, let before = annotationsBefore {
      finished = Set(surface.map(\.id)).subtracting(before.map(\.annotation.id))
    }
    if !finished.isEmpty || !surface.isEqual(to: content.annotationsOnSurface) {
      var new = content
      if let before = annotationsBefore { new.annotations = before }
      if !isUnfinished, new.annotationsOnSurface.isEqual(to: surface) {
        // It was taken back, and so is what it belonged to meanwhile.
        annotationsBefore = nil
      } else {
        new = content
        new.adopt(surface, new: finished, before: annotationsBefore)
        if !isUnfinished { new.finishParts() }
      }
      isAdopting = isUnfinished
      content = new
      isAdopting = false
      if !isUnfinished, !isPageInWindow { followContent() }
    }
    if !isChoosingImages, !selection.isEmpty,
      tools.tool != .select || tools.selectedAnnotation != nil
    {
      selection = []
    }
    updateSummary()
  }

  /// Adds what arrived while the user was typing. Not at once: a press may have ended the typing, and
  /// nothing should move under the pointer.
  func typingEnded() {
    guard !waiting.isEmpty else { return }
    Task { addWaiting() }
  }

  /// Remembers one step to undo for the tools, which know only the Annotations.
  func recordToolStep() {
    var before = content
    if let annotationsBefore {
      before.annotations = annotationsBefore
      // The Board may have made something else of what the tools show, such as several parts.
      if !tools.content.annotations.isEqual(to: content.annotationsOnSurface) {
        content.finishParts()
        if content.isSame(as: before) {
          self.annotationsBefore = nil
          return
        }
      }
    }
    recordStep(from: before)
  }

  /// Shows the tools the Annotations as they are now. While images move it can wait.
  private func followWithTools() {
    guard running == nil, !isAdopting else { return }
    tools.follow(content.annotationsOnSurface, size: content.imageBounds.size)
  }
}

/// What the bars of the window show about the Board. It changes seldom, unlike the content, so a
/// drag does not lay the bars out again for each frame.
public struct BoardSummary: Equatable, Sendable {
  /// Whether nothing is on the Board.
  public private(set) var isEmpty = true
  /// How the images lie now. After the user moved one to another row, that may no longer be what was
  /// chosen.
  public private(set) var layout = BoardLayout.grid
  /// What lies beneath the images.
  public private(set) var background = BoardBackground.white
  /// Whether an image or an Annotation is chosen.
  public private(set) var hasSelection = false
  /// Whether the order of what is chosen matters. Images in rows do not overlap.
  public private(set) var canStack = false
  /// Whether the chosen images lie on all others.
  public private(set) var isSelectionInFront = false
  /// The same for the bottom.
  public private(set) var isSelectionAtBack = false
  /// Whether the crop tool has one image to work on.
  public private(set) var canCrop = false

  init() {}

  init(
    _ content: BoardContent, selection: Set<BoardImage.ID>, annotation: AnnotationID?,
    isCropping: Bool
  ) {
    canCrop = selection.count == 1 && !isCropping
    isEmpty = content.images.isEmpty
    layout = BoardPlacement.shownLayout(of: content)
    background = content.background
    hasSelection = !selection.isEmpty
    canStack = hasSelection && !content.layout.isTidy
    if let one = content.annotations.first(where: { $0.annotation.id == annotation }) {
      // Those of two images have no order that anybody could see.
      let others = content.annotations.filter {
        $0.owner == one.owner || !$0.owner.isOnImage || !one.owner.isOnImage
      }
      (hasSelection, canStack) = (true, true)
      isSelectionInFront = others.last?.annotation.id == annotation
      isSelectionAtBack = others.first?.annotation.id == annotation
      return
    }
    guard canStack else { return }
    let ids = content.images.map(\.id)
    isSelectionInFront = ids.suffix(selection.count).allSatisfy(selection.contains)
    isSelectionAtBack = ids.prefix(selection.count).allSatisfy(selection.contains)
  }
}

/// What Cropt needs to show the Board.
@MainActor
public protocol BoardPresenting: AnyObject {
  /// Whether the user has not closed the window. One that is minimised or covered is open.
  var isOpen: Bool { get }
  /// Opens the window for `board` in front of every app and with the keyboard, or brings it there
  /// when it is open.
  func show(_ board: Board)
  /// Brings the window forward if it is open. One the user minimised stays in the Dock.
  func bringForwardIfOpen()
}
