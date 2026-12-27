import AppKit
import CroptCore

/// Takes the keys while the user writes on the image.
///
/// A text view of macOS does all the work of typing: accents, input methods, emoji, selecting and
/// the insertion point. It does not draw the letters. The canvas below draws them, as the Export
/// will, and this view places its insertion point by the same measures.
@MainActor
final class EditorTextView: NSTextView {
  /// What the view tells the canvas.
  struct Handlers {
    /// Called with all of the text after every change.
    let textChanged: (String) -> Void
    /// Called when the user presses Escape.
    let escaped: () -> Void
    /// Called when the keys go somewhere else.
    let ended: () -> Void
  }

  /// The text it writes in.
  let field: AnnotationID
  private let handlers: Handlers
  // The text view keeps only a weak link to it.
  private let storage: NSTextStorage
  private let ownUndoManager = UndoManager()
  private var attributes: [NSAttributedString.Key: Any] = [:]

  init(_ field: TypingField, handlers: Handlers) {
    self.field = field.id
    self.handlers = handlers
    storage = NSTextStorage(string: field.text)
    let layout = LayoutWithoutLetters()
    // Lines end only where the user ends them.
    let container = NSTextContainer(size: CGSize(width: 1_000_000, height: 1_000_000))
    container.lineFragmentPadding = 0
    layout.addTextContainer(container)
    storage.addLayoutManager(layout)
    super.init(frame: .zero, textContainer: container)
    isHorizontallyResizable = false
    isVerticallyResizable = false
    drawsBackground = false
    clipsToBounds = true  // The colour of a selected line would go on to the right.
    allowsUndo = true
    isRichText = false
    usesFontPanel = false
    // Nothing changes what the user typed, and no service of macOS reads it.
    enabledTextCheckingTypes = 0
    isContinuousSpellCheckingEnabled = false
    inlinePredictionType = .no
    writingToolsBehavior = .none
    setAccessibilityLabel("Text on the image")
    setSelectedRange(NSRange(location: storage.length, length: 0))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("EditorTextView is only created in code")
  }

  /// Puts the view over `field`. `origin` is the field's top left corner in the canvas, where each
  /// pixel of the image has `scale` points.
  func show(_ field: TypingField, at origin: CGPoint, scale: CGFloat) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.minimumLineHeight = field.lineHeight
    paragraph.maximumLineHeight = field.lineHeight
    paragraph.alignment = .left
    let new: [NSAttributedString.Key: Any] = [
      .font: field.font as NSFont, .paragraphStyle: paragraph,
    ]
    if !NSDictionary(dictionary: new).isEqual(to: attributes) {
      attributes = new
      storage.setAttributes(new, range: NSRange(location: 0, length: storage.length))
      typingAttributes = new
    }
    insertionPointColor = NSColor(cgColor: field.color.cgColor) ?? .black

    // Measured in pixels of the image, so the letters are as wide here as in the image: macOS
    // spaces them differently at each size.
    // The room at both sides is for the insertion point, which is as wide as half a letter at most.
    let room = field.lineHeight / 2
    let size = CGSize(width: field.box.width + 2 * room, height: field.box.height)
    textContainerInset = CGSize(width: room, height: 0)
    setFrameOrigin(CGPoint(x: origin.x - room * scale, y: origin.y))
    setFrameSize(CGSize(width: size.width * scale, height: size.height * scale))
    setBoundsSize(size)
    needsDisplay = true
  }

  /// Adds the line under letters that an input method can still change, such as an accent that waits
  /// for its letter.
  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    guard hasMarkedText(), let layoutManager = unsafe layoutManager,
      let textContainer = unsafe textContainer
    else { return }
    let marked = unsafe layoutManager.glyphRange(
      forCharacterRange: markedRange(), actualCharacterRange: nil)
    let area = layoutManager.boundingRect(forGlyphRange: marked, in: textContainer)
      .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
    let width = area.height / 16
    insertionPointColor.setFill()
    CGRect(x: area.minX, y: area.maxY - width, width: area.width, height: width).fill()
  }

  // MARK: Changes

  override func didChangeText() {
    super.didChangeText()
    handlers.textChanged(string)
  }

  override var undoManager: UndoManager? { ownUndoManager }

  override func paste(_ sender: Any?) {
    guard let text = NSPasteboard.general.string(forType: .string) else { return }
    insertText(TypingField.cleaned(text), replacementRange: selectedRange())
  }

  override func pasteAsPlainText(_ sender: Any?) { paste(sender) }
  override func pasteAsRichText(_ sender: Any?) { paste(sender) }
  override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [] }

  override func insertTab(_ sender: Any?) {
    insertText(TypingField.cleaned("\t"), replacementRange: selectedRange())
  }

  override func insertLineBreak(_ sender: Any?) { insertNewline(sender) }

  // MARK: Leaving

  override func cancelOperation(_ sender: Any?) { handlers.escaped() }
  // Escape would otherwise offer words.
  override func complete(_ sender: Any?) { handlers.escaped() }

  override func resignFirstResponder() -> Bool {
    let resigns = super.resignFirstResponder()
    if resigns { handlers.ended() }
    return resigns
  }

  // MARK: Commands

  /// Without selected letters, ⌘C copies the image, as everywhere else in the Editor.
  override func copy(_ sender: Any?) {
    if selectedRange().length > 0 {
      super.copy(sender)
    } else {
      unsafe nextResponder?.tryToPerform(#selector(NSText.copy(_:)), with: sender)
    }
  }

  override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
    item.action == #selector(NSText.copy(_:)) || super.validateUserInterfaceItem(item)
  }

  // Its commands change fonts, or send what is written to other apps.
  override func menu(for event: NSEvent) -> NSMenu? { nil }
}

/// Knows where every letter is, and draws none.
private final class LayoutWithoutLetters: NSLayoutManager {
  override func drawGlyphs(forGlyphRange glyphs: NSRange, at origin: CGPoint) {}

  /// The letters are below the view, so the colour behind selected ones must let them through.
  override func drawBackground(forGlyphRange glyphs: NSRange, at origin: CGPoint) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.saveGState()
    context.setAlpha(0.5)
    super.drawBackground(forGlyphRange: glyphs, at: origin)
    context.restoreGState()
  }
}
