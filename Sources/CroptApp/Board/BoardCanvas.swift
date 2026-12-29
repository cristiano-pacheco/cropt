import AppKit
import CroptCore

/// Shows the part of the Board that `Board.viewport` says, with everything on it.
///
/// `BoardCanvas+Zoom` zooms and pans, and `BoardCanvas+Pointer` has the rest of the pointer and keys.
@MainActor
final class BoardCanvas: NSView {
  let board: Board
  let viewState = BoardViewState()
  /// The image that a click would choose now.
  var hovered: BoardImage.ID? {
    didSet { if hovered != oldValue { needsLayout = true } }
  }
  /// Where the pointer was last during a drag, in points of this view.
  var dragLocation: CGPoint?
  /// Runs during a drag, because the Board scrolls at the edge while the pointer rests there.
  var dragLink: CADisplayLink?
  /// The corner of the chosen image that a press would take hold of now.
  var hoveredCorner: BoxHandle?
  /// Whether a drag pans.
  var isSpaceDown = false
  /// Where the pointer was last during a drag that pans, in this view.
  var panLocation: CGPoint?
  private let layers = BoardLayers()
  /// What VoiceOver reads. They stay the same, so it does not lose its place.
  var elements: [BoardImage.ID: BoardImageElement] = [:]
  /// Whether the window got another size since it was last shown. Everything then goes with it at
  /// once.
  private var isResized = true
  /// Whether the fingers zoomed or panned since it was last shown.
  private var followsFingers = false

  init(board: Board) {
    self.board = board
    super.init(frame: .zero)
    wantsLayer = true
    clipsToBounds = true
    layer?.backgroundColor = DesignColor.canvas.nsColor.cgColor
    layer?.addSublayer(layers.root)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero,
        options: [
          .activeInKeyWindow, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate,
        ],
        owner: self))
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityEnabled(true)
    setAccessibilityLabel("Images on the Board")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("BoardCanvas is only created in code")
  }

  // CroptCore measures from the top left corner, so this view does too.
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }

  private var screenScale: CGFloat { unsafe window?.backingScaleFactor ?? 1 }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    isResized = true
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    isResized = true
    needsLayout = true
  }

  // MARK: Showing

  /// Shows the Board as it is now. Call it after every change. However many there are, they are
  /// drawn once for each frame.
  func boardChanged() { needsLayout = true }

  override func layout() {
    super.layout()
    board.windowHasRoom(for: bounds.size, screenScale: screenScale)
    let scene = board.scene
    let viewport = board.viewport
    layers.show(
      scene,
      marks: BoardLayers.Marks(
        selection: board.selection, hovered: board.isDragging ? nil : hovered,
        lifted: board.lifted, held: board.held, resized: board.resized, corners: board.corners,
        snap: board.snap, marquee: board.marquee),
      at: viewport.transform, screenScale: screenScale,
      motion: isResized ? nil : .boardMakesRoom,
      glide: isResized || followsFingers ? nil : .boardZoom)
    isResized = false
    followsFingers = false
    viewState.show(viewport)
    if !board.isDragging { updateElements(of: scene) }
  }

  /// Shows the part of the Board that its viewport says now. When it `glides`, the user sees the
  /// way there, unless they turned movements off.
  func showViewport(glides: Bool = false) {
    if !glides { followsFingers = true }
    needsLayout = true
  }

  /// Where the pointer is on the Board.
  func boardPoint(of event: NSEvent) -> CGPoint {
    board.viewport.boardPoint(at: location(of: event))
  }
}
