import AppKit
import CroptCore
import SwiftUI

/// The window of the Board: the page between two bars, as in the Editor.
///
/// It also answers the main menu's items, such as Copy and Save.
@MainActor
final class BoardWindow: NSWindow, NSWindowDelegate {
  private static let smallestSize = CGSize(width: 1080, height: 500)

  private let board: Board
  private let dragOut: DragOutHandlers
  private let perform: (BoardAction) -> Void
  /// Called when the window closes. The Board stays.
  private let closed: () -> Void
  private let dropTarget: BoardDropTarget
  private let canvas: BoardCanvas
  private let dropFrame = BoardDropFrame()
  private var viewState: BoardViewState { canvas.viewState }
  private var emptyState: NSView?
  private var buttons: WindowButtons?
  private var updates: Task<Void, Never>?

  /// Opens in the middle of `screen`, or at `place`, where the user left it. `drops` is what the
  /// user can drop on it.
  init(
    board: Board, screen: NSScreen?, at place: CGRect? = nil, drops: [BoardDrop],
    dragOut: DragOutHandlers, perform: @escaping (BoardAction) -> Void,
    closed: @escaping () -> Void
  ) {
    self.board = board
    self.dragOut = dragOut
    dropTarget = BoardDropTarget(drops)
    self.perform = perform
    self.closed = closed
    canvas = BoardCanvas(board: board)
    let contentFrame = Self.contentFrame(on: screen)
    super.init(
      contentRect: contentFrame,
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    // See `EditorWindow` for why each of these is as it is.
    setFrameOrigin(contentFrame.origin)
    title = "Board"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    titlebarSeparatorStyle = .none
    toolbar = NSToolbar()
    toolbarStyle = .unifiedCompact
    appearance = NSAppearance(named: .aqua)
    backgroundColor = DesignColor.bar.nsColor
    isReleasedWhenClosed = false
    isRestorable = false
    contentMinSize = Self.smallestSize
    autorecalculatesKeyViewLoop = true
    delegate = self
    layOutContent()
    if let place { setFrame(place, display: false) }
    buttons = WindowButtons(of: self)
    makeFirstResponder(canvas)
    followBoard()
  }

  /// Counts a size of the crop that is still being typed into the bar.
  private func leaveSizeField() {
    guard board.crop != nil, (firstResponder as? NSTextView)?.isFieldEditor == true else { return }
    makeFirstResponder(canvas)
  }

  private func performAfterTyping(_ action: BoardAction) {
    leaveSizeField()
    perform(action)
  }

  private var dragOutAfterTyping: DragOutHandlers {
    var handlers = dragOut
    handlers.fileForDragging = { [weak self, dragOut] in
      self?.leaveSizeField()
      return dragOut.fileForDragging()
    }
    return handlers
  }

  private func layOutContent() {
    let topBar = host(
      BoardTopBar(
        board: board, view: viewState, perform: { [weak self] in self?.performAfterTyping($0) },
        focusCanvas: { [weak self] in
          guard let self else { return }
          makeFirstResponder(canvas)
        }))
    let bottomBar = host(
      BoardBottomBar(
        board: board, view: viewState, undo: { [weak canvas] in canvas?.undo() },
        redo: { [weak canvas] in canvas?.redo() }, zoom: { [weak canvas] in canvas?.zoom($0) },
        dragOut: dragOutAfterTyping,
        perform: { [weak self] in self?.performAfterTyping($0) }))
    let emptyState = host(BoardEmptyState(board: board, view: viewState, perform: perform))
    emptyState.sizingOptions = [.intrinsicContentSize]
    self.emptyState = emptyState
    let content = dropTarget
    // In the order of the Tab key. What an empty Board says lies over the canvas.
    for view in [topBar, canvas, emptyState, dropFrame, bottomBar] {
      view.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(view)
    }
    for view in [topBar, canvas, dropFrame, bottomBar] {
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor).isActive = true
      view.trailingAnchor.constraint(equalTo: content.trailingAnchor).isActive = true
    }
    NSLayoutConstraint.activate([
      topBar.topAnchor.constraint(equalTo: content.topAnchor),
      topBar.heightAnchor.constraint(equalToConstant: Metrics.barHeight),
      canvas.topAnchor.constraint(equalTo: topBar.bottomAnchor),
      canvas.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),
      dropFrame.topAnchor.constraint(equalTo: canvas.topAnchor),
      dropFrame.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
      bottomBar.heightAnchor.constraint(equalToConstant: Metrics.barHeight),
      bottomBar.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      emptyState.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
      emptyState.centerYAnchor.constraint(equalTo: canvas.centerYAnchor),
    ])
    contentView = content
    content.isTargetedChanged = { [weak self] in
      self?.viewState.isDropTarget = $0
      self?.updateDropFrame()
    }
    boardChanged()
    content.layoutSubtreeIfNeeded()
  }

  private func host(_ view: some View) -> NSHostingView<some View> {
    let host = NSHostingView(rootView: view)
    host.sizingOptions = [.minSize]
    host.safeAreaRegions = []
    return host
  }

  /// Shows every change, whoever made it.
  private func followBoard() {
    let changes = Observations { [board] in
      _ = (board.content, board.selection, board.lifted, board.marquee, board.viewport)
      _ = (board.crop?.content, board.crop?.isDragging, board.crop?.cropSnap)
      _ = (board.tools.tool, board.tools.selectedAnnotation?.id, board.tools.style)
    }
    updates = Task { [weak self] in
      for await _ in changes {
        guard let self else { return }
        boardChanged()
      }
    }
  }

  private func boardChanged() {
    canvas.boardChanged()
    emptyState?.isHidden = !board.summary.isEmpty
    updateDropFrame()
  }

  /// An empty Board shows with `BoardEmptyState` that it takes a drop.
  private func updateDropFrame() {
    dropFrame.isHidden = !viewState.isDropTarget || board.summary.isEmpty
  }

  /// Most of `screen`, because several images lie side by side.
  private static func contentFrame(on screen: NSScreen?) -> CGRect {
    let room = screen?.visibleFrame ?? CGRect(origin: .zero, size: smallestSize)
    let size = CGSize(
      width: min(max(1200, smallestSize.width), room.width * 0.85).rounded(),
      height: min(max(760, smallestSize.height), room.height * 0.85).rounded())
    return CGRect(
      x: (room.midX - size.width / 2).rounded(), y: (room.midY - size.height / 2).rounded(),
      width: size.width, height: size.height)
  }

  /// The Board stays, and closing its window is a way to finish a crop or a text.
  func windowWillClose(_ notification: Notification) {
    leaveSizeField()
    board.applyCrop()
    board.tools.finishTyping()
    updates?.cancel()
    closed()
  }

  // MARK: Full screen

  func windowWillEnterFullScreen(_ notification: Notification) { viewState.isFullScreen = true }

  func windowWillExitFullScreen(_ notification: Notification) { viewState.isFullScreen = false }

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

  /// The user can now let go of a key that nobody here hears of.
  func windowDidResignKey(_ notification: Notification) { canvas.isSpaceDown = false }

  // MARK: Main menu

  @objc func addImages(_ sender: Any?) { perform(.add) }
  /// Always possible, because looking first whether there is an image would read the clipboard.
  @objc func paste(_ sender: Any?) {
    // Also when a bar has the keyboard meanwhile.
    if let text = canvas.typing.view { text.paste(sender) } else { perform(.paste) }
  }
  @objc func copy(_ sender: Any?) { performAfterTyping(.copy) }
  @objc func saveDocument(_ sender: Any?) { performAfterTyping(.save) }
  @objc func undo(_ sender: Any?) { canvas.undo() }
  @objc func redo(_ sender: Any?) { canvas.redo() }
  @objc func duplicate(_ sender: Any?) { board.duplicateSelection() }
  @objc override func selectAll(_ sender: Any?) { board.selectAll() }
  @objc func zoomIn(_ sender: Any?) { canvas.zoom(.larger) }
  @objc func zoomOut(_ sender: Any?) { canvas.zoom(.smaller) }
  @objc func zoomToActualSize(_ sender: Any?) { canvas.zoom(.exactly(1)) }
  @objc func zoomToFit(_ sender: Any?) { canvas.zoom(.fit) }

  override func validateMenuItem(_ item: NSMenuItem) -> Bool {
    switch item.action {
    case #selector(copy(_:)), #selector(saveDocument), #selector(selectAll):
      !board.summary.isEmpty
    case #selector(undo): board.canUndo
    case #selector(redo): viewState.canRedo(on: board)
    case #selector(duplicate): board.summary.hasSelection && board.crop == nil
    default: super.validateMenuItem(item)
    }
  }
}
