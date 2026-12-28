import AppKit
import CroptCore

/// Shows the image through the Editor's renderer, and turns the pointer into positions on it.
///
/// It lies in a scroll view, which asks it to draw only what is visible.
@MainActor
final class EditorCanvas: NSView {
  /// The space around the image, in points. It leaves room to grab the crop's edges.
  static let margin = Metrics.Space.vast
  static let surroundings = DesignColor.canvas.nsColor
  /// How far the pointer may miss, in points.
  private static let tolerance: CGFloat = 7

  /// What the pointer does while its button is down.
  enum Press {
    case tool
    case pan(from: CGPoint)
  }

  /// Whether a drag moves the image, whatever the tool.
  var isSpaceDown = false
  let viewState = EditorViewState()
  let editor: Editor
  var press: Press?
  /// Where the pointer was last during a drag with the tool, in the window.
  var dragLocation: CGPoint?
  /// The part of the image the view has room for now.
  private(set) var area: CGRect
  /// What `draw` showed last, or will show.
  private var drawn: EditorContent
  /// The crop, or the handles of the selected Annotation. They are drawn apart from the image: a
  /// crop drag does not redraw the image, and the handles can never be in the Export.
  private let overlay = EditorOverlay()
  /// Takes the keys while the user writes on the image.
  private(set) var textView: EditorTextView?
  /// The style of the text being written, to notice when the toolbar changes it.
  private var typingStyle = AnnotationStyle()

  init(editor: Editor) {
    self.editor = editor
    area = editor.shownArea
    drawn = editor.content
    super.init(frame: .zero)
    // Otherwise macOS may ask it to draw over the bars.
    clipsToBounds = true
    overlay.autoresizingMask = [.width, .height]
    overlay.drawContent = { [weak self] in self?.drawOverlay() }
    addSubview(overlay)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseMoved, .cursorUpdate],
        owner: self))
    setAccessibilityRole(.image)
    setAccessibilityLabel("Image being edited")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("EditorCanvas is only created in code")
  }

  // CroptCore measures from the top left corner, so this view does too.
  override var isFlipped: Bool { true }
  override var isOpaque: Bool { true }
  override var acceptsFirstResponder: Bool { true }

  // MARK: Zoom

  /// Points on screen for each image pixel.
  var pointsPerPixel: CGFloat { viewState.zoom / screenScale }
  private var screenScale: CGFloat { unsafe window?.backingScaleFactor ?? 1 }

  /// What the window has room for, in screen pixels.
  private var canvasInPixels: CGSize {
    let room = enclosingScrollView?.contentSize ?? .zero
    return CGSize(width: room.width * screenScale, height: room.height * screenScale)
  }
  private var marginInPixels: CGFloat { Self.margin * screenScale }

  private var fittingZoom: CGFloat {
    EditorZoom.fitting(area.size, in: canvasInPixels, margin: marginInPixels)
  }

  func showAtOpeningZoom() {
    let zoom = EditorZoom.opening(area.size, in: canvasInPixels, margin: marginInPixels)
    viewState.isFitted = zoom == fittingZoom
    apply(zoom)
    scroll(.zero)
  }

  /// Changes the zoom, and keeps what is in the middle of the window there.
  func zoom(_ change: ZoomChange) {
    let zoom = viewState.zoom
    switch change {
    case .larger: setZoom(EditorZoom.step(above: zoom), around: middle)
    case .smaller: setZoom(EditorZoom.step(below: zoom), around: middle)
    case .exactly(let zoom): setZoom(zoom, around: middle)
    case .fit:
      viewState.isFitted = true
      apply(fittingZoom)
    }
  }

  /// `point` is in this view. The part of the image under it stays under it.
  func setZoom(_ zoom: CGFloat, around point: CGPoint) {
    let smallest = EditorZoom.whole(area.size, in: canvasInPixels, margin: marginInPixels)
    let zoom = EditorZoom.limited(zoom, smallest: smallest)
    viewState.isFitted = false
    let onImage = imagePoint(at: point)
    let offset = CGPoint(x: point.x - visibleRect.minX, y: point.y - visibleRect.minY)
    apply(zoom)
    keep(onImage, at: offset)
  }

  private func apply(_ zoom: CGFloat) {
    viewState.zoom = zoom
    setFrameSize(
      CGSize(
        width: area.width * pointsPerPixel + 2 * Self.margin,
        height: area.height * pointsPerPixel + 2 * Self.margin))
    showTextView()
    needsDisplay = true
    overlay.needsDisplay = true
  }

  /// Scrolls until `onImage` is `offset` away from the top left corner of the visible part.
  private func keep(_ onImage: CGPoint, at offset: CGPoint) {
    let point = viewPoint(of: onImage)
    scroll(CGPoint(x: point.x - offset.x, y: point.y - offset.y))
  }

  private var middle: CGPoint { CGPoint(x: visibleRect.midX, y: visibleRect.midY) }

  /// Shows the Editor as it is now. Call it after every change.
  func editorChanged() {
    if !editor.content.hasSameAnnotations(as: drawn) { needsDisplay = true }
    drawn = editor.content
    let newArea = editor.shownArea
    if newArea != area { showNewArea(newArea) }
    showTextView()
    overlay.needsDisplay = true
  }

  /// Shows another part of the image, as large as an Editor that opens would show it. The part that
  /// both have moves from its old place to the new one.
  private func showNewArea(_ newArea: CGRect) {
    let common = area.intersection(newArea)
    let old = convert(viewRect(of: common), to: nil)
    area = newArea
    showAtOpeningZoom()
    let new = viewRect(of: common)
    let motion = Motion.cropZoom.following(.current)
    guard motion.moves, new.width > 0 else { return }
    let start = convert(old, from: nil)
    let scale = start.width / new.width
    let animation = CABasicAnimation(keyPath: "transform")
    animation.fromValue = CATransform3DMakeAffineTransform(
      CGAffineTransform(
        a: scale, b: 0, c: 0, d: scale, tx: start.minX - scale * new.minX,
        ty: start.minY - scale * new.minY))
    animation.duration = motion.duration
    animation.timingFunction = CAMediaTimingFunction(name: motion.timing)
    layer?.add(animation, forKey: "zoom")
  }

  override func resize(withOldSuperviewSize oldSize: NSSize) {
    super.resize(withOldSuperviewSize: oldSize)
    refit()
  }

  /// The window moved to a display with another number of pixels per point.
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    guard unsafe window != nil else { return }
    if viewState.isFitted { refit() } else { apply(viewState.zoom) }
  }

  private func refit() {
    guard viewState.isFitted else { return }
    let zoom = fittingZoom
    if zoom != viewState.zoom { apply(zoom) }
  }

  // MARK: Positions

  func imagePoint(at point: CGPoint) -> CGPoint {
    CGPoint(
      x: (point.x - Self.margin) / pointsPerPixel + area.minX,
      y: (point.y - Self.margin) / pointsPerPixel + area.minY)
  }

  /// Where `point`, a position on the image, is in this view.
  func viewPoint(of point: CGPoint) -> CGPoint {
    CGPoint(
      x: (point.x - area.minX) * pointsPerPixel + Self.margin,
      y: (point.y - area.minY) * pointsPerPixel + Self.margin)
  }

  func viewRect(of rect: CGRect) -> CGRect {
    CGRect(
      origin: viewPoint(of: rect.origin),
      size: CGSize(width: rect.width * pointsPerPixel, height: rect.height * pointsPerPixel))
  }

  func location(of event: NSEvent) -> CGPoint {
    convert(event.locationInWindow, from: nil)
  }

  var toleranceInPixels: CGFloat { Editor.pointerTolerance / pointsPerPixel }

  // MARK: Writing

  /// Shows the view for the keys over the text being written, or removes it.
  func showTextView() {
    let field = editor.typingField
    if let textView, textView.fieldID != field?.id { remove(textView) }
    guard let field else { return }
    let view = textView ?? addTextView(for: field)
    followTypingStyle(in: view)
    view.show(field, at: viewPoint(of: field.box.origin), scale: pointsPerPixel)
  }

  /// Puts a change of colour or size among the letters to undo, in the order they were made.
  private func followTypingStyle(in view: EditorTextView) {
    let old = typingStyle
    guard editor.style != old else { return }
    typingStyle = editor.style
    view.breakUndoCoalescing()
    // Undoing comes back here, and that is what makes it possible to redo.
    view.undoManager?.registerUndo(withTarget: self) { canvas in
      canvas.editor.restyle { $0 = old }
      canvas.showTextView()
    }
  }

  private func addTextView(for field: TypingField) -> EditorTextView {
    let view = EditorTextView(
      field,
      handlers: EditorTextView.Handlers(
        textChanged: { [weak self] in self?.textChanged(to: $0) },
        escaped: { [weak self] in
          self?.editor.stepBack()
          self?.showTextView()  // At once, so the next key already chooses a tool.
        }))
    typingStyle = editor.style
    textView = view
    addSubview(view, positioned: .below, relativeTo: overlay)
    unsafe window?.makeFirstResponder(view)
    return view
  }

  private func remove(_ view: EditorTextView) {
    textView = nil
    viewState.canRedoTyping = false
    view.inputContext?.discardMarkedText()
    if unsafe window?.firstResponder === view { unsafe window?.makeFirstResponder(self) }
    view.removeFromSuperview()
  }

  private func textChanged(to text: String) {
    editor.write(text)
    updateRedo()
    // At once, so the letters are never behind the insertion point.
    editorChanged()
  }

  /// While the user types, takes back the last letters or their style, and then the typing as a
  /// whole.
  func undo() {
    if let typing = textView?.undoManager, typing.canUndo { typing.undo() } else { editor.undo() }
    updateRedo()
  }

  /// Makes the last undone change again.
  func redo() {
    if let typing = textView?.undoManager, typing.canRedo { typing.redo() } else { editor.redo() }
    updateRedo()
  }

  private func updateRedo() {
    viewState.canRedoTyping = textView?.undoManager?.canRedo == true
  }

  // MARK: Keyboard

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      isSpaceDown = true
      if press == nil { NSCursor.openHand.set() }
      return
    }
    if nudge(with: event) { return }
    // Turns Escape and Return into commands, and letters into text.
    interpretKeyEvents([event])
  }

  override func keyUp(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " { isSpaceDown = false }
    super.keyUp(with: event)
  }

  override func resignFirstResponder() -> Bool {
    isSpaceDown = false
    return super.resignFirstResponder()
  }

  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(cancelOperation):
      editor.stepBack()
    case #selector(insertNewline) where editor.isCropping:
      editor.applyCrop()
    case #selector(insertNewline):
      _ = editor.editSelectedText()
    case #selector(deleteBackward), #selector(deleteForward):
      editor.deleteSelection()
    // From the image to the bars, for whoever uses no pointer.
    case #selector(insertTab):
      unsafe window?.selectNextKeyView(self)
    case #selector(insertBacktab):
      unsafe window?.selectPreviousKeyView(self)
    default:
      break
    }
  }

  override func insertText(_ insertString: Any) {
    if let key = insertString as? String { editor.chooseTool(withKey: key) }
  }

  // MARK: Drawing

  override func draw(_ dirtyRect: NSRect) {
    Self.surroundings.setFill()
    dirtyRect.fill()
    guard let context = NSGraphicsContext.current?.cgContext else { return }

    drawPaper(in: dirtyRect)

    context.saveGState()
    context.translateBy(x: Self.margin, y: Self.margin)
    context.scaleBy(x: pointsPerPixel, y: pointsPerPixel)
    context.translateBy(x: -area.minX, y: -area.minY)
    // Not `editor.content`: AppKit draws a view again when something observable it read here
    // changes, so every step of a crop drag would draw the image.
    editor.renderer.draw(drawn, showing: area, in: context)
    context.restoreGState()
  }

  /// What shows through where the image is transparent, with a shadow and an edge around it, so a
  /// white image does not end in nothing.
  private func drawPaper(in dirtyRect: CGRect) {
    let paper = viewRect(of: area)
    NSGraphicsContext.saveGraphicsState()
    // While the user scrolls inside a large image, there is no shadow to draw.
    if !paper.contains(dirtyRect) { Elevation.image.nsShadow.set() }
    DesignColor.surface.nsColor.setFill()
    paper.fill()
    NSGraphicsContext.restoreGraphicsState()
    guard !paper.contains(dirtyRect) else { return }
    let edge = NSBezierPath(rect: paper.insetBy(dx: -0.25, dy: -0.25))
    edge.lineWidth = 0.5
    DesignColor.surfaceEdge.nsColor.setStroke()
    edge.stroke()
  }
}
