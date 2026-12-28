import AppKit
import CroptCore
import Observation

/// What the toolbar shows about the canvas.
@MainActor
@Observable
final class EditorViewState {
  /// How many screen pixels each image pixel gets.
  fileprivate(set) var zoom: CGFloat = 1
  /// Whether some of the typing was undone and can come back.
  fileprivate(set) var canRedoTyping = false

  /// Whether `EditorCanvas.redo` would do something.
  func canRedo(in editor: Editor) -> Bool { canRedoTyping || editor.canRedo }
}

/// A change of zoom the user can ask for.
enum ZoomChange {
  case larger
  case smaller
  case fit
  case exactly(CGFloat)
}

/// Shows the image through the Editor's renderer, and turns the pointer into positions on it.
///
/// It lies in a scroll view, which asks it to draw only what is visible.
@MainActor
final class EditorCanvas: NSView {
  /// The space around the image, in points. It leaves room to grab the crop's edges.
  static let margin: CGFloat = 24
  static let surroundings = NSColor(white: 0.92, alpha: 1)
  /// How far the pointer may miss, in points.
  private static let tolerance: CGFloat = 7
  private static let handleSize: CGFloat = 9

  /// What the pointer does while its button is down.
  private enum Press {
    case tool
    case pan(from: CGPoint)
  }

  let viewState = EditorViewState()
  private let editor: Editor
  private var press: Press?
  /// The part of the image the view has room for now.
  private var area: CGRect
  /// What `draw` showed last, or will show.
  private var drawn: EditorContent
  /// The crop, or the handles of the selected Annotation. They are drawn apart from the image: a
  /// crop drag does not redraw the image, and the handles can never be in the Export.
  private let overlay = EditorOverlay()
  /// Takes the keys while the user writes on the image.
  private var textView: EditorTextView?
  /// The style of the text being written, to notice when the toolbar changes it.
  private var typingStyle = AnnotationStyle()
  /// Whether the zoom follows the size of the window, to keep the whole image visible.
  private var isFitted = true

  init(editor: Editor) {
    self.editor = editor
    area = editor.shownArea
    drawn = editor.content
    super.init(frame: .zero)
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
  private var pointsPerPixel: CGFloat { viewState.zoom / screenScale }
  private var screenScale: CGFloat { unsafe window?.backingScaleFactor ?? 1 }

  /// The room for the image, in screen pixels.
  private var roomInPixels: CGSize {
    let room = enclosingScrollView?.contentSize ?? .zero
    return CGSize(
      width: max(1, room.width - 2 * Self.margin) * screenScale,
      height: max(1, room.height - 2 * Self.margin) * screenScale)
  }

  func showAtOpeningZoom() {
    let zoom = EditorZoom.opening(area.size, in: roomInPixels)
    isFitted = zoom == EditorZoom.fitting(area.size, in: roomInPixels)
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
      isFitted = true
      apply(EditorZoom.fitting(area.size, in: roomInPixels))
    }
  }

  /// `point` is in this view. The part of the image under it stays under it.
  private func setZoom(_ zoom: CGFloat, around point: CGPoint) {
    let smallest = EditorZoom.fitting(area.size, in: roomInPixels)
    let zoom = EditorZoom.limited(zoom, smallest: smallest)
    isFitted = false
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
    if newArea != area {
      let onImage = imagePoint(at: middle)
      let offset = CGPoint(x: visibleRect.width / 2, y: visibleRect.height / 2)
      area = newArea
      if isFitted {
        apply(EditorZoom.fitting(area.size, in: roomInPixels))
      } else {
        apply(viewState.zoom)
        keep(onImage, at: offset)
      }
    }
    showTextView()
    overlay.needsDisplay = true
    unsafe window?.isDocumentEdited = editor.hasUnexportedChanges
  }

  override func resize(withOldSuperviewSize oldSize: NSSize) {
    super.resize(withOldSuperviewSize: oldSize)
    refit()
  }

  /// The window moved to a display with another number of pixels per point.
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    guard unsafe window != nil else { return }
    if isFitted { refit() } else { apply(viewState.zoom) }
  }

  private func refit() {
    guard isFitted else { return }
    let zoom = EditorZoom.fitting(area.size, in: roomInPixels)
    if zoom != viewState.zoom { apply(zoom) }
  }

  // MARK: Positions

  private func imagePoint(at point: CGPoint) -> CGPoint {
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

  private func viewRect(of rect: CGRect) -> CGRect {
    CGRect(
      origin: viewPoint(of: rect.origin),
      size: CGSize(width: rect.width * pointsPerPixel, height: rect.height * pointsPerPixel))
  }

  private func location(of event: NSEvent) -> CGPoint {
    convert(event.locationInWindow, from: nil)
  }

  private var toleranceInPixels: CGFloat { Self.tolerance / pointsPerPixel }

  // MARK: Writing

  /// Shows the view for the keys over the text being written, or removes it.
  private func showTextView() {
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

  // MARK: Pointer

  override func mouseDown(with event: NSEvent) {
    let point = location(of: event)
    defer { showTextView() }
    if event.clickCount == 2, editor.tool == .select,
      editor.editText(at: imagePoint(at: point), tolerance: toleranceInPixels)
    {
      return
    }
    if editor.press(at: imagePoint(at: point), tolerance: toleranceInPixels) {
      press = .tool
    } else {
      press = .pan(from: event.locationInWindow)
      NSCursor.closedHand.set()
    }
  }

  override func mouseDragged(with event: NSEvent) {
    switch press {
    case .tool:
      // Lets a drag reach parts of a tall image that are not visible yet.
      autoscroll(with: event)
      editor.drag(to: imagePoint(at: location(of: event)))
    case .pan(let last):
      let now = event.locationInWindow
      scroll(
        CGPoint(x: visibleRect.minX - (now.x - last.x), y: visibleRect.minY + (now.y - last.y)))
      press = .pan(from: now)
    case nil:
      break
    }
  }

  override func mouseUp(with event: NSEvent) {
    if case .tool = press { editor.release() }
    press = nil
    showTextView()  // A click with the text tool starts the typing.
    updateCursor(at: location(of: event))
  }

  override func mouseMoved(with event: NSEvent) {
    updateCursor(at: location(of: event))
  }

  override func cursorUpdate(with event: NSEvent) {
    updateCursor(at: location(of: event))
  }

  private func updateCursor(at point: CGPoint) {
    if let textView, textView.frame.contains(point) { return NSCursor.iBeam.set() }
    let point = imagePoint(at: point)
    guard editor.tool != .crop else { return updateCropCursor(at: point) }
    switch editor.annotationPart(at: point, tolerance: toleranceInPixels) {
    case .handle(.box(let handle)):
      NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
    case .handle(.point), .body:
      NSCursor.pointingHand.set()
    case nil where editor.tool == .select:
      NSCursor.openHand.set()
    case nil:
      NSCursor.crosshair.set()
    }
  }

  private func updateCropCursor(at point: CGPoint) {
    switch editor.cropPart(at: point, tolerance: toleranceInPixels) {
    case .handle(let handle):
      NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
    case .inside where editor.content.crop != area:
      NSCursor.openHand.set()
    case .inside, .outside:
      NSCursor.crosshair.set()
    }
  }

  override func magnify(with event: NSEvent) {
    setZoom(viewState.zoom * (1 + event.magnification), around: location(of: event))
  }

  override func scrollWheel(with event: NSEvent) {
    // With a mouse, ⌘ and the wheel zoom.
    guard event.modifierFlags.contains(.command) else { return super.scrollWheel(with: event) }
    let speed: CGFloat = event.hasPreciseScrollingDeltas ? 0.005 : 0.1
    setZoom(
      viewState.zoom * exp(event.scrollingDeltaY * speed), around: location(of: event))
  }

  // MARK: Keyboard

  override func keyDown(with event: NSEvent) {
    // Turns Escape and Return into commands, and letters into text.
    interpretKeyEvents([event])
  }

  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(cancelOperation):
      editor.stepBack()
    case #selector(insertNewline) where editor.tool == .crop:
      // Leaves the crop as it is and shows the result.
      editor.choose(.select)
    case #selector(insertNewline):
      _ = editor.editSelectedText()
    case #selector(deleteBackward), #selector(deleteForward):
      editor.deleteSelection()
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

    // Shows through where the image is transparent.
    NSColor.white.setFill()
    viewRect(of: area).fill()

    context.saveGState()
    context.translateBy(x: Self.margin, y: Self.margin)
    context.scaleBy(x: pointsPerPixel, y: pointsPerPixel)
    context.translateBy(x: -area.minX, y: -area.minY)
    // Not `editor.content`: AppKit draws a view again when something observable it read here
    // changes, so every step of a crop drag would draw the image.
    editor.renderer.draw(drawn, showing: area, in: context)
    context.restoreGState()
  }

  private func drawOverlay() {
    if editor.tool == .crop {
      drawCrop()
    } else if let annotation = editor.selectedAnnotation {
      if let frame = annotation.selectionFrame {
        drawFrame(viewRect(of: frame).insetBy(dx: -3, dy: -3))  // Beside it, not over it.
      }
      // While typing, the pointer places the insertion point.
      guard !editor.isTyping else { return }
      for handle in annotation.handles { drawHandle(at: handle.position) }
    }
  }

  private func drawCrop() {
    let crop = viewRect(of: editor.content.crop)
    let shade = NSBezierPath(rect: viewRect(of: area))
    shade.append(NSBezierPath(rect: crop))
    shade.windingRule = .evenOdd
    NSColor.black.withAlphaComponent(0.5).setFill()
    shade.fill()

    drawFrame(crop)
    for handle in BoxHandle.allCases {
      drawHandle(at: handle.position(on: editor.content.crop))
    }
  }

  /// White with a dark edge, so it is visible on any image. `rect` is in this view.
  private func drawFrame(_ rect: CGRect) {
    for (color, width) in [(NSColor.black, 3), (NSColor.white, 1)] as [(NSColor, CGFloat)] {
      let border = NSBezierPath(rect: rect)
      border.lineWidth = width
      color.setStroke()
      border.stroke()
    }
  }

  /// `position` is on the image.
  private func drawHandle(at position: CGPoint) {
    let square = NSBezierPath(
      rect: CGRect(origin: viewPoint(of: position), size: .zero)
        .insetBy(dx: -Self.handleSize / 2, dy: -Self.handleSize / 2))
    NSColor.white.setFill()
    square.fill()
    NSColor.black.setStroke()
    square.stroke()
  }
}

/// Lies over the image, for what is not part of it.
private final class EditorOverlay: NSView {
  var drawContent: () -> Void = {}

  // The same coordinates as the canvas below it.
  override var isFlipped: Bool { true }
  // The canvas handles the pointer.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    drawContent()
  }
}

extension BoxHandle {
  fileprivate var cursorPosition: NSCursor.FrameResizePosition {
    switch self {
    case .topLeft: .topLeft
    case .top: .top
    case .topRight: .topRight
    case .right: .right
    case .bottomRight: .bottomRight
    case .bottom: .bottom
    case .bottomLeft: .bottomLeft
    case .left: .left
    }
  }
}
