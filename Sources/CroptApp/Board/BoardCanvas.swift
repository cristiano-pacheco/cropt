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
  /// What a press would take hold of on an Annotation now.
  var hoveredPart: AnnotationPart?
  /// Whether the pointer is over the Board.
  var isPointerInside = false
  /// Whether a drag pans.
  var isSpaceDown = false
  /// Where the pointer was last during a drag that pans, in this view.
  var panLocation: CGPoint?
  private let layers = BoardLayers()
  /// The handles of the selected Annotation, or the frame of the crop.
  private let overlay = EditorOverlay()
  /// The whole image while the user crops it.
  private let cropView = BoardCropView()
  /// Takes the keys while the user writes on an image.
  private(set) lazy var typing = CanvasTyping(
    board.tools, on: self, below: overlay,
    handlers: CanvasTyping.Handlers(
      changed: { [weak self] in self?.showTyping() },
      escaped: { [weak self] in
        self?.board.stepBack()
        self?.showTyping()  // At once, so the next key already chooses a tool.
      },
      canRedoChanged: { [weak self] in self?.viewState.canRedoTyping = $0 }))
  /// What VoiceOver reads. They stay the same, so it does not lose its place.
  var elements: [BoardElement.Subject: BoardElement] = [:]
  /// Draws the Annotations sharply after the last step of a zoom.
  private var rest: Task<Void, Never>?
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
    // Beneath the views on the canvas.
    layers.root.zPosition = -1
    cropView.frame = bounds
    cropView.autoresizingMask = [.width, .height]
    cropView.isHidden = true
    addSubview(cropView)
    overlay.frame = bounds
    overlay.autoresizingMask = [.width, .height]
    overlay.drawContent = { [weak self] in self?.drawHandles() }
    addSubview(overlay)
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
    let isMoving = isResized || followsFingers
    let hasAnnotation = board.tools.selectedAnnotation != nil
    layers.show(
      scene,
      marks: BoardLayers.Marks(
        // The frame of the crop stands for the selection, which would show at the corners behind it.
        selection: board.crop == nil ? board.selection : [], hovered: showsHovered ? hovered : nil,
        lifted: board.lifted, held: board.held, resized: board.resized,
        annotation: board.tools.selectedAnnotation?.id, corners: board.corners,
        snap: board.snap, marquee: board.marquee),
      at: viewport.transform, screenScale: screenScale,
      isResting: !isMoving && !board.isDragging, motion: isResized ? nil : .boardMakesRoom,
      // The handles, the crop and the text being written are views, which do not glide along.
      glide: isMoving || hasAnnotation || board.crop != nil ? nil : .boardZoom)
    cropView.show(board.crop, toView: viewport.transform)
    overlay.isHidden = !hasAnnotation && board.crop == nil
    overlay.needsDisplay = true
    showTextView()
    isResized = false
    followsFingers = false
    rest?.cancel()
    if isMoving { showAgainAtRest() }
    viewState.show(viewport)
    if !board.isDragging { updateElements(of: scene) }
  }

  private var showsHovered: Bool {
    !board.isDragging && board.crop == nil && board.tools.tool == .select
  }

  /// Fingers send steps without an end, so this waits until no other comes.
  private func showAgainAtRest() {
    rest = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(150))
      if !Task.isCancelled { self?.needsLayout = true }
    }
  }

  // MARK: Annotations

  private func drawHandles() {
    if board.crop != nil { return drawCrop() }
    guard let (annotation, toBoard) = board.selectedAnnotation else { return }
    SelectionMarks(
      annotation: annotation, isTyping: board.tools.isTyping,
      place: toBoard.concatenating(board.viewport.transform)
    ).draw()
  }

  private func showTextView() {
    let toBoard = board.selectedAnnotation?.toBoard ?? .identity
    typing.show(board.typingField, at: toBoard.concatenating(board.viewport.transform))
  }

  /// Puts the keyboard into the text being written, or takes it back, without waiting for the next
  /// frame.
  func showTyping() {
    showTextView()
    boardChanged()
  }

  /// While the user types, takes back the last letters or their style, and then the typing as a
  /// whole.
  func undo() {
    if !typing.undo() { board.undo() }
  }

  /// Makes the last undone change again.
  func redo() {
    if !typing.redo() { board.redo() }
  }

  // MARK: Moving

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
