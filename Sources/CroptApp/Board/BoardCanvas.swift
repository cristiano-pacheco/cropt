import AppKit
import CroptCore

/// Shows the page of the Board with everything on it, and turns the pointer into positions on it.
@MainActor
final class BoardCanvas: NSView {
  /// The space around the page, in points on screen.
  private static let margin = Metrics.Space.vast

  let board: Board
  /// The image that a click would choose now.
  var hovered: BoardImage.ID? {
    didSet { if hovered != oldValue { needsLayout = true } }
  }
  /// Where the pointer was last during a drag, in points of this view.
  var dragLocation: CGPoint?
  private let layers = BoardLayers()
  /// What VoiceOver reads. They stay the same, so it does not lose its place.
  var elements: [BoardImage.ID: BoardImageElement] = [:]

  /// Turns points of the Board into points of this view. Every position goes through it.
  private(set) var place = CGAffineTransform.identity
  /// Whether the page has to be whole and in the middle again, as after the window got another size.
  private var needsFit = true
  /// What the page was fitted for.
  private var fitted: (count: Int, layout: BoardLayout) = (0, .grid)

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
        options: [.activeInKeyWindow, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited],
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
    needsFit = true
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsFit = true
    needsLayout = true
  }

  // MARK: Showing

  /// Shows the Board as it is now. Call it after every change. However many there are, they are
  /// drawn once for each frame.
  func boardChanged() { needsLayout = true }

  override func layout() {
    super.layout()
    let scene = board.scene
    // A window that changes its size takes the page with it at once.
    let isResized = needsFit
    updatePlace(for: scene)
    layers.show(
      scene,
      marks: BoardLayers.Marks(
        selection: board.selection, hovered: board.isDragging ? nil : hovered,
        lifted: board.lifted, held: board.held, resized: board.resized, corners: board.corners,
        snap: board.snap, marquee: board.marquee),
      at: place, screenScale: screenScale, motion: isResized ? nil : .boardMakesRoom)
    if !board.isDragging { updateElements(of: scene) }
  }

  // MARK: Positions

  /// Points on screen for each point of the Board.
  var zoom: CGFloat { place.a }

  /// Where the pointer is on the Board.
  func boardPoint(of event: NSEvent) -> CGPoint {
    convert(event.locationInWindow, from: nil).applying(place.inverted())
  }

  /// The page stays where it is while the user works, and never moves under a drag. Otherwise the
  /// user would lose the place they look at. It is only fitted again when images came, another
  /// layout was chosen, or a part would be outside.
  private func updatePlace(for scene: BoardScene) {
    // The next images have nothing to do with the place of those that are gone.
    if scene.page.isEmpty { needsFit = true }
    guard !scene.page.isEmpty, !board.isDragging else { return }
    let new = (count: scene.pictures.count, layout: board.content.layout)
    let isInside = bounds.contains(scene.page.applying(place))
    guard needsFit || new.count > fitted.count || new.layout != fitted.layout || !isInside else {
      return fitted = new
    }
    needsFit = false
    fitted = new
    place = fittingPlace(of: scene.page)
  }

  /// All of `page`, in the middle. It is never enlarged: one point of the Board is then one on the
  /// screen, the size that the images had.
  private func fittingPlace(of page: CGRect) -> CGAffineTransform {
    let room = bounds.insetBy(dx: Self.margin, dy: Self.margin)
    let zoom = max(0.001, min(1, room.width / page.width, room.height / page.height))
    // On whole screen pixels, so an image at 100% stays sharp.
    let corner = CGPoint(
      x: ((bounds.midX - page.width * zoom / 2) * screenScale).rounded() / screenScale,
      y: ((bounds.midY - page.height * zoom / 2) * screenScale).rounded() / screenScale)
    return CGAffineTransform(
      a: zoom, b: 0, c: 0, d: zoom, tx: corner.x - page.minX * zoom, ty: corner.y - page.minY * zoom
    )
  }
}
