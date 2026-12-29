import AppKit
import CroptCore
import SwiftUI

/// The window of one Editor: the image between two bars.
///
/// It also answers the main menu's items, such as Undo and Zoom In.
@MainActor
final class EditorWindow: NSWindow, NSWindowDelegate {
  private static let smallestSize = CGSize(width: 940, height: 500)

  let editor: Editor
  private let handlers: EditorHandlers
  /// Counts a size that is still being typed. Every way out of the window goes through here.
  private lazy var handlersAfterTyping = EditorHandlers(
    perform: { [weak self, handlers] action, editor in
      self?.leaveSizeField()
      handlers.perform(action, editor)
    },
    focusChanged: handlers.focusChanged,
    prepareForDragging: handlers.prepareForDragging,
    fileForDragging: { [weak self, handlers] editor in
      self?.leaveSizeField()
      return handlers.fileForDragging(editor)
    },
    dragEnded: handlers.dragEnded)
  private let canvas: EditorCanvas
  private let scrollView: EditorScrollView
  private var buttons: WindowButtons?
  private var updates: Task<Void, Never>?

  /// Opens in the middle of `screen`.
  init(editor: Editor, handlers: EditorHandlers, screen: NSScreen?) {
    self.editor = editor
    self.handlers = handlers
    canvas = EditorCanvas(editor: editor)
    scrollView = EditorScrollView(showing: canvas)
    let contentFrame = Self.contentFrame(for: editor, on: screen)
    super.init(
      contentRect: contentFrame,
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false
    )
    // macOS moves a new window to the main display when the other one is on its left. The canvas
    // reads the scale of the display below, so the window has to be there by then.
    setFrameOrigin(contentFrame.origin)
    // The bar lies where the title was. The title still names the window for VoiceOver.
    title = editor.title
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    titlebarSeparatorStyle = .none
    // An empty one gives the window large corners. A higher style would reach over the image, and
    // macOS would blur the image there.
    toolbar = NSToolbar()
    toolbarStyle = .unifiedCompact
    // Always light with dark text, whatever the system theme.
    appearance = NSAppearance(named: .aqua)
    backgroundColor = DesignColor.bar.nsColor
    isReleasedWhenClosed = false
    // macOS would keep a picture of the window on disk to open it again after a crash.
    isRestorable = false
    contentMinSize = Self.smallestSize
    // Tab also reaches controls that come later, such as the sizes of a crop.
    autorecalculatesKeyViewLoop = true
    delegate = self
    layOutContent()
    buttons = WindowButtons(of: self)
    makeFirstResponder(canvas)
    followEditor()
  }

  /// Gives the keyboard to the image, unless the user is writing on it. A size that is being typed
  /// into a field of the toolbar counts then.
  private func focusImage() {
    if !editor.isTyping { makeFirstResponder(canvas) }
  }

  /// Leaves a field of the toolbar, which applies its value. Everything else keeps the keyboard.
  private func leaveSizeField() {
    if (firstResponder as? NSTextView)?.isFieldEditor == true { makeFirstResponder(canvas) }
  }

  private func layOutContent() {
    let toolbar = host(
      EditorToolbar(
        editor: editor, view: canvas.viewState, handlers: handlersAfterTyping,
        focusImage: { [weak self] in self?.focusImage() }))
    let bottomBar = host(
      EditorBottomBar(
        editor: editor, view: canvas.viewState, handlers: handlersAfterTyping,
        undo: { [weak canvas] in canvas?.undo() }, redo: { [weak canvas] in canvas?.redo() },
        zoom: { [weak canvas] in canvas?.zoom($0) },
        display: { [weak self] in self?.screen.flatMap(Display.init) }))
    let advice = host(AdvicePill(editing: editor))
    advice.sizingOptions = [.intrinsicContentSize]
    let content = NSView()
    // In the order of the Tab key. The advice lies over the image.
    for view in [toolbar, scrollView, bottomBar, advice] {
      view.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(view)
    }
    for view in [toolbar, scrollView, bottomBar] {
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor).isActive = true
      view.trailingAnchor.constraint(equalTo: content.trailingAnchor).isActive = true
    }
    NSLayoutConstraint.activate([
      toolbar.topAnchor.constraint(equalTo: content.topAnchor),
      toolbar.heightAnchor.constraint(equalToConstant: Metrics.barHeight),
      scrollView.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
      scrollView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),
      bottomBar.heightAnchor.constraint(equalToConstant: Metrics.barHeight),
      bottomBar.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      // The pill keeps this distance free around itself.
      advice.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
      advice.centerXAnchor.constraint(equalTo: content.centerXAnchor),
    ])
    contentView = content
    content.layoutSubtreeIfNeeded()
    canvas.showAtOpeningZoom()
  }

  private func host(_ view: some View) -> NSHostingView<some View> {
    let host = NSHostingView(rootView: view)
    host.sizingOptions = [.minSize]
    // The bars go up to the edge of the window, under its buttons.
    host.safeAreaRegions = []
    return host
  }

  /// Redraws the image after every change, whoever made it.
  private func followEditor() {
    let changes = Observations { [editor] in
      (editor.content, editor.tool, editor.shownArea, editor.selectedAnnotation?.id)
    }
    updates = Task { [weak self] in
      for await _ in changes {
        guard let self else { return }
        canvas.editorChanged()
      }
    }
  }

  /// How much of the window a scroll bar takes: nothing where it lies over the image.
  private static var scrollBarWidth: CGFloat {
    NSScroller.preferredScrollerStyle == .legacy
      ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
  }

  /// In the middle of `screen`, and large enough for the image when the display allows it.
  private static func contentFrame(for editor: Editor, on screen: NSScreen?) -> CGRect {
    let scale = screen?.backingScaleFactor ?? 1
    let image = editor.renderer.imageBounds.size
    let room = screen?.visibleFrame ?? CGRect(origin: .zero, size: smallestSize)
    let margins = 2 * EditorCanvas.margin
    let wanted = image.height / scale + margins + 2 * Metrics.barHeight
    let height = min(max(wanted, smallestSize.height), room.height * 0.85)
    // With a mouse, macOS shows a scroll bar beside a tall image. Without room for it, a second one
    // would appear below.
    let scrollBar = wanted > height ? scrollBarWidth : 0
    let width = max(image.width / scale + margins + scrollBar, smallestSize.width)
    let size = CGSize(width: min(width, room.width * 0.85), height: height)
    return CGRect(
      x: (room.midX - size.width / 2).rounded(), y: (room.midY - size.height / 2).rounded(),
      width: size.width, height: size.height)
  }

  // MARK: Closing

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    // The controller closes the window. The Thumbnail keeps the changes.
    handlersAfterTyping.perform(.close, editor)
    return false
  }

  // MARK: Full screen

  func windowWillEnterFullScreen(_ notification: Notification) {
    canvas.viewState.isFullScreen = true
  }

  func windowWillExitFullScreen(_ notification: Notification) {
    canvas.viewState.isFullScreen = false
  }

  /// macOS calls this after every event, also after it laid out the title bar.
  func windowDidUpdate(_ notification: Notification) { buttons?.place() }

  func windowDidExitFullScreen(_ notification: Notification) { buttons?.place() }

  /// The empty toolbar would cover the bar.
  func window(
    _ window: NSWindow,
    willUseFullScreenPresentationOptions options: NSApplication.PresentationOptions
  ) -> NSApplication.PresentationOptions {
    [.fullScreen, .autoHideMenuBar, .autoHideDock, .autoHideToolbar]
  }

  /// The user can now copy from the Thumbnail, or let go of a key that nobody here hears of.
  func windowDidResignKey(_ notification: Notification) {
    leaveSizeField()
    canvas.isSpaceDown = false
  }

  func windowWillClose(_ notification: Notification) {
    updates?.cancel()
  }

  // MARK: Main menu

  @objc func undo(_ sender: Any?) { canvas.undo() }
  @objc func redo(_ sender: Any?) { canvas.redo() }
  @objc func duplicate(_ sender: Any?) { editor.duplicateSelection() }
  @objc func copy(_ sender: Any?) { handlersAfterTyping.perform(.copy, editor) }
  @objc func saveDocument(_ sender: Any?) { handlersAfterTyping.perform(.save, editor) }
  @objc func finish(_ sender: Any?) { handlersAfterTyping.perform(.close, editor) }
  @objc func zoomIn(_ sender: Any?) { canvas.zoom(.larger) }
  @objc func zoomOut(_ sender: Any?) { canvas.zoom(.smaller) }
  @objc func zoomToActualSize(_ sender: Any?) { canvas.zoom(.exactly(1)) }
  @objc func zoomToFit(_ sender: Any?) { canvas.zoom(.fit) }

  override func validateMenuItem(_ item: NSMenuItem) -> Bool {
    switch item.action {
    case #selector(undo): editor.canUndo
    case #selector(duplicate): editor.selectedAnnotation != nil && !editor.isCropping
    case #selector(redo): canvas.viewState.canRedo(in: editor)
    default: super.validateMenuItem(item)
    }
  }
}
