import AppKit
import CroptCore

/// Shows the page of the Board with everything on it, always whole and in the middle.
@MainActor
final class BoardCanvas: NSView {
  /// The space around the page, in points on screen.
  private static let margin = Metrics.Space.vast

  /// What to show. Set it after every change of the Board.
  var scene: BoardScene? {
    didSet { needsLayout = true }
  }
  private let layers = BoardLayers()
  private var elements: [NSAccessibilityElement] = []

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    clipsToBounds = true
    layer?.backgroundColor = DesignColor.canvas.nsColor.cgColor
    layer?.addSublayer(layers.root)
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
    guard let scene else { return }
    let place = placement(of: scene.page)
    layers.show(scene, at: place, screenScale: screenScale)
    updateElements(of: scene, at: place)
  }

  /// Turns points of the Board into points of this view. The page is never enlarged: one point of
  /// the Board is then one on the screen, the size that the images had.
  private func placement(of page: CGRect) -> CGAffineTransform {
    guard !page.isEmpty else { return .identity }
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

  // MARK: Accessibility

  /// VoiceOver reads each image. Layers say nothing by themselves.
  private func updateElements(of scene: BoardScene, at place: CGAffineTransform) {
    elements = scene.pictures.enumerated().map { index, picture in
      let element = NSAccessibilityElement()
      element.setAccessibilityRole(.image)
      element.setAccessibilityLabel("Image \(index + 1) of \(scene.pictures.count)")
      element.setAccessibilityParent(self)
      let frame = picture.frame.applying(place)
      element.setAccessibilityFrameInParentSpace(
        // The accessibility of macOS measures from the bottom left corner.
        CGRect(
          x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height))
      return element
    }
    setAccessibilityChildren(elements)
  }
}
