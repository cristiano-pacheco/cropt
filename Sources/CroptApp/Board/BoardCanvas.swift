import AppKit
import CroptCore

/// Shows the part of the Board that `Board.viewport` says, with everything on it.
///
/// `BoardCanvas+Zoom` zooms and pans, and `BoardCanvas+Pointer` has the rest of the pointer and keys.
@MainActor
final class BoardCanvas: NSView {
  let board: Board
  let viewState = BoardViewState()
  /// Whether a drag pans.
  var isSpaceDown = false
  /// Where the pointer was last during a drag that pans, in this view.
  var panLocation: CGPoint?
  private let layers = BoardLayers()
  private var shownViewport: BoardViewport?
  private var images: [(element: NSAccessibilityElement, frame: CGRect)] = []

  init(board: Board) {
    self.board = board
    super.init(frame: .zero)
    wantsLayer = true
    clipsToBounds = true
    layer?.backgroundColor = DesignColor.canvas.nsColor.cgColor
    layer?.addSublayer(layers.root)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseMoved, .cursorUpdate],
        owner: self))
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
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
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  override func layout() {
    super.layout()
    board.windowHasRoom(for: bounds.size, screenScale: screenScale)
    showViewport()
    placeElements()
  }

  /// Shows what is on the Board. Call it after every change.
  func show(_ scene: BoardScene) {
    layers.show(scene)
    showViewport()
    makeElements(for: scene)
  }

  /// Shows the part of the Board that its viewport says now. When it `glides`, the user sees the
  /// way there, unless they turned movements off.
  func showViewport(glides: Bool = false) {
    let viewport = board.viewport
    guard viewport != shownViewport else { return }
    shownViewport = viewport
    layers.move(
      to: viewport.transform, screenScale: screenScale,
      motion: glides ? Motion.boardZoom.following(.current) : nil)
    viewState.show(viewport)
    placeElements()
  }

  // MARK: Accessibility

  /// VoiceOver reads each image. Layers say nothing by themselves.
  private func makeElements(for scene: BoardScene) {
    images = scene.pictures.enumerated().map { index, picture in
      let element = NSAccessibilityElement()
      element.setAccessibilityRole(.image)
      element.setAccessibilityLabel("Image \(index + 1) of \(scene.pictures.count)")
      element.setAccessibilityParent(self)
      return (element, picture.frame)
    }
    setAccessibilityChildren(images.map(\.element))
    placeElements()
  }

  private func placeElements() {
    for (element, frame) in images {
      let frame = board.viewport.windowRect(of: frame)
      element.setAccessibilityFrameInParentSpace(
        // The accessibility of macOS measures from the bottom left corner.
        CGRect(
          x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height))
    }
  }
}
