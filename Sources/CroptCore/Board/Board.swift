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
  /// How long after an arrow key the next one belongs to the same step to undo, in seconds. The same
  /// as in the Editor.
  private static let nudgePause: TimeInterval = 1

  /// Everything on the Board as it is now. `change` changes it, as one step to undo.
  public private(set) var content = BoardContent() {
    didSet { updateSummary() }
  }
  /// The images the user chose. They are not part of `content`, so undo does not change them.
  public private(set) var selection: Set<BoardImage.ID> = [] {
    didSet { updateSummary() }
  }
  /// What the bars of the window show.
  public private(set) var summary = BoardSummary()
  /// The only history of the Board. What changes an image or an Annotation records here too, with
  /// `recordStep`.
  private var history = EditHistory<BoardContent>()
  /// The drag in progress.
  private var running: BoardDrag?
  /// Images that arrived during a drag. They come in after it.
  private var waiting: [ImportedImage] = []
  /// The images that an arrow key moved last, until something else changes.
  private var lastNudge: (ids: Set<BoardImage.ID>, time: TimeInterval)?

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

  init() {}

  /// What the Board looks like, for the window. The Export uses the same.
  public var scene: BoardScene { BoardScene(content) }

  /// Tells the flat image of what is here now from others, or `nil` when nobody started to export
  /// it. It compares the scenes, so no change has to report itself, and undoing one counts too.
  var imageID: Export.ID? {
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
    let new = BoardSummary(content, selection: selection)
    if new != summary { summary = new }
  }

  // MARK: Changes

  /// Makes one change that the user can undo. During a drag it does nothing.
  func change(_ body: (inout BoardContent) -> Void) {
    guard running == nil else { return }
    var new = content
    body(&new)
    guard !new.isSame(as: content) else { return }
    recordStep(from: content)
    show(new)
  }

  /// Remembers `before` as one step to undo, for whoever changes `content` in more than one go.
  func recordStep(from before: BoardContent) {
    lastNudge = nil
    history.record(before)
  }

  private func show(_ version: BoardContent) {
    content = version
    selection.formIntersection(version.images.map(\.id))
    followContent()
  }

  /// Puts new images on the Board.
  func add(_ images: [ImportedImage]) {
    guard running == nil else { return waiting += images }
    guard !images.isEmpty else { return }
    change { BoardPlacement.add(images.map(BoardImage.init), to: &$0) }
    selection = []
    // The user wants to see what came in, wherever they were looking.
    zoom(.fit)
  }

  /// Arranges all images in `layout`, and also the ones that come later.
  public func choose(_ layout: BoardLayout) {
    // Nothing moves, so there would be nothing to see when it is undone.
    guard !content.images.isEmpty else { return BoardPlacement.choose(layout, in: &content) }
    change { BoardPlacement.choose(layout, in: &$0) }
  }

  // MARK: Undo

  /// Whether there is a change to undo.
  public var canUndo: Bool { !history.earlier.isEmpty }
  /// Whether there is a change to redo.
  public var canRedo: Bool { !history.later.isEmpty }

  /// Takes the last change back. During a drag, takes back only that.
  public func undo() {
    lastNudge = nil
    if running != nil { return cancelDrag() }
    if let previous = history.undo(from: content) { show(previous) }
  }

  /// Makes the last undone change again.
  public func redo() {
    lastNudge = nil
    guard running == nil, let next = history.redo(from: content) else { return }
    show(next)
  }

  // MARK: The selection

  /// The topmost image at `point`, or `nil`.
  public func image(at point: CGPoint) -> BoardImage.ID? { content.image(at: point)?.id }

  /// Chooses only this image.
  public func select(_ id: BoardImage.ID) {
    if running == nil, content.images.contains(where: { $0.id == id }) { selection = [id] }
  }

  /// Chooses every image.
  public func selectAll() {
    if running == nil { selection = Set(content.images.map(\.id)) }
  }

  /// Chooses the image after the chosen ones in reading order, or before them. Without a pointer
  /// this is the way to reach each image.
  public func selectNext(forward: Bool) {
    let order = content.readingOrder
    guard running == nil, !order.isEmpty else { return }
    let chosen = order.indices.filter { selection.contains(order[$0]) }
    let index =
      forward
      ? chosen.last.map { min($0 + 1, order.count - 1) } ?? 0
      : chosen.first.map { max($0 - 1, 0) } ?? order.count - 1
    selection = [order[index]]
  }

  /// Leaves what the user is doing: first the drag, then the selection.
  public func stepBack() {
    if running != nil { cancelDrag() } else { selection = [] }
  }

  /// Deletes the chosen images.
  public func deleteSelection() {
    change { BoardPlacement.remove(selection, from: &$0) }
  }

  /// Puts a copy of each chosen image after it, or beside it in Free, and chooses the copies.
  public func duplicateSelection() {
    guard running == nil, !selection.isEmpty else { return }
    var copies: Set<BoardImage.ID> = []
    change { copies = BoardPlacement.duplicate(selection, in: &$0) }
    selection = copies
  }

  /// Puts the chosen images on all others. Only in Free, because in rows nothing overlaps.
  public func bringSelectionToFront() {
    stack { chosen, others in others + chosen }
  }

  /// Puts the chosen images below all others. Only in Free.
  public func sendSelectionToBack() {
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
    guard running == nil, !selection.isEmpty else { return }
    var new = content
    if content.layout.isTidy {
      BoardPlacement.step(selection, by: distance, in: &new)
    } else {
      BoardPlacement.move(framesOfSelection, by: distance, in: &new)
    }
    guard !new.isSame(as: content) else { return }
    let isNext = lastNudge.map { $0.ids == selection && time - $0.time <= Self.nudgePause }
    if isNext != true { recordStep(from: content) }
    lastNudge = (selection, time)
    content = new
    // It would look as if nothing moved if the page came back to the middle each time.
    if !isPageInWindow { followContent() }
  }

  private var framesOfSelection: [BoardImage.ID: CGRect] {
    Dictionary(
      uniqueKeysWithValues: content.images.filter { selection.contains($0.id) }
        .map { ($0.id, $0.frame) })
  }

  // MARK: The pointer
  // All points are in points of the Board.

  /// Whether the user holds something, or draws an area to choose images.
  public var isDragging: Bool { running?.isMoving == true }
  /// The images that follow the pointer over a tidy layout, and where each one is. Their frames in
  /// `scene` are the places where they will land.
  public var lifted: [BoardImage.ID: CGRect] { running?.lifted ?? [:] }
  /// The images that follow the pointer in Free.
  public var held: Set<BoardImage.ID> { running?.held ?? [] }
  /// The area that the user draws to choose the images it touches.
  public var marquee: CGRect? { running?.marquee }

  /// Starts a click or a drag. With `extending`, it adds to the selection or takes away from it.
  public func press(at point: CGPoint, extending: Bool = false) {
    cancelDrag()
    lastNudge = nil
    let before = selection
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

  /// Follows the pointer to `point`. `zoom` is how many points on screen one of the Board has now.
  /// Returns whether other images made room.
  @discardableResult
  public func drag(to point: CGPoint, zoom: CGFloat) -> Bool {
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
      var new = content
      BoardPlacement.move(start, by: drag.distance, in: &new)
      content = new
      return false
    }
  }

  /// Ends the click or the drag. All of a drag is one step to undo.
  public func release() {
    guard let drag = running else { return }
    running = nil
    if case .move(_, let clicked) = drag.kind {
      if drag.isMoving {
        // Only now, or the images would change their size under the pointer.
        var new = content
        BoardPlacement.layOut(&new)
        if !new.isSame(as: drag.before) { recordStep(from: drag.before) }
        show(new)
      } else if let clicked {
        // A click on one of several chosen images chooses only that one.
        selection = [clicked]
      }
    }
    addWaiting()
  }

  /// Ends the drag and puts everything back as it was before.
  public func cancelDrag() {
    guard let drag = running else { return }
    running = nil
    if drag.isMoving {
      content = drag.before
      selection = drag.selection
    }
    addWaiting()
  }

  private func addWaiting() {
    let images = waiting
    waiting = []
    add(images)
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
  /// Whether an image is chosen.
  public private(set) var hasSelection = false
  /// Whether the order of the chosen images matters. In rows nothing overlaps.
  public private(set) var canStack = false
  /// Whether the chosen images lie on all others.
  public private(set) var isSelectionInFront = false
  /// The same for the bottom.
  public private(set) var isSelectionAtBack = false

  init() {}

  init(_ content: BoardContent, selection: Set<BoardImage.ID>) {
    isEmpty = content.images.isEmpty
    layout = BoardPlacement.shownLayout(of: content)
    hasSelection = !selection.isEmpty
    canStack = hasSelection && !content.layout.isTidy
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
