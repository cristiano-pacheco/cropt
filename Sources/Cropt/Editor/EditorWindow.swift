import AppKit
import CroptCore
import SwiftUI

/// The window of one Editor: a toolbar above the image.
///
/// It also answers the main menu's items, such as Undo and Zoom In.
@MainActor
final class EditorWindow: NSWindow, NSWindowDelegate {
  private static let smallestSize = CGSize(width: 860, height: 480)

  private let editor: Editor
  private let handlers: EditorHandlers
  private let canvas: EditorCanvas
  private let scrollView: EditorScrollView
  private var updates: Task<Void, Never>?

  init(editor: Editor, handlers: EditorHandlers) {
    self.editor = editor
    self.handlers = handlers
    canvas = EditorCanvas(editor: editor)
    scrollView = EditorScrollView(showing: canvas)
    super.init(
      contentRect: CGRect(origin: .zero, size: Self.size(for: editor)),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    title = "Editor"
    // Always light with dark text, whatever the system theme.
    appearance = NSAppearance(named: .aqua)
    backgroundColor = .white
    isReleasedWhenClosed = false
    contentMinSize = Self.smallestSize
    delegate = self
    layOutContent()
    center()
    makeFirstResponder(canvas)
    followEditor()
  }

  private func layOutContent() {
    let toolbar = NSHostingView(
      rootView: EditorToolbar(
        editor: editor, view: canvas.viewState, handlers: handlers,
        undo: { [weak canvas] in canvas?.undo() }, redo: { [weak canvas] in canvas?.redo() },
        zoom: { [weak canvas] in canvas?.zoom($0) }))
    toolbar.sizingOptions = [.minSize]
    let content = NSView()
    for view in [toolbar, scrollView] {
      view.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(view)
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor).isActive = true
      view.trailingAnchor.constraint(equalTo: content.trailingAnchor).isActive = true
    }
    NSLayoutConstraint.activate([
      toolbar.topAnchor.constraint(equalTo: content.topAnchor),
      toolbar.heightAnchor.constraint(equalToConstant: EditorToolbar.height),
      scrollView.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
      scrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])
    contentView = content
    content.layoutSubtreeIfNeeded()
    canvas.showAtOpeningZoom()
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

  /// Large enough for the image when the display allows it.
  private static func size(for editor: Editor) -> CGSize {
    let screen = NSScreen.main
    let scale = screen?.backingScaleFactor ?? 1
    let image = editor.renderer.imageBounds.size
    let most = screen?.visibleFrame.size ?? smallestSize
    let margins = 2 * EditorCanvas.margin
    return CGSize(
      width: min(max(image.width / scale + margins, smallestSize.width), most.width * 0.85),
      height: min(
        max(image.height / scale + margins + EditorToolbar.height, smallestSize.height),
        most.height * 0.85))
  }

  // MARK: Closing

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    // The controller closes the window, after asking about changes when there are any.
    handlers.perform(.close, editor)
    return false
  }

  func windowWillClose(_ notification: Notification) {
    updates?.cancel()
  }

  // MARK: Main menu

  @objc func undo(_ sender: Any?) { canvas.undo() }
  @objc func redo(_ sender: Any?) { canvas.redo() }
  @objc func copy(_ sender: Any?) { handlers.perform(.copy, editor) }
  @objc func saveDocument(_ sender: Any?) { handlers.perform(.save, editor) }
  @objc func zoomIn(_ sender: Any?) { canvas.zoom(.larger) }
  @objc func zoomOut(_ sender: Any?) { canvas.zoom(.smaller) }
  @objc func zoomToActualSize(_ sender: Any?) { canvas.zoom(.exactly(1)) }
  @objc func zoomToFit(_ sender: Any?) { canvas.zoom(.fit) }

  override func validateMenuItem(_ item: NSMenuItem) -> Bool {
    switch item.action {
    case #selector(undo): editor.canUndo
    case #selector(redo): editor.canRedo || canvas.viewState.canRedoTyping
    default: super.validateMenuItem(item)
    }
  }
}
