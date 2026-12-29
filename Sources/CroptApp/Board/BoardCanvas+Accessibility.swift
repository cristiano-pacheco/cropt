import AppKit
import CroptCore

/// What VoiceOver finds on the Board. Layers say nothing by themselves.
extension BoardCanvas {
  /// One element for each image, in reading order.
  func updateElements(of scene: BoardScene) {
    let pictures = Dictionary(uniqueKeysWithValues: scene.pictures.map { ($0.id, $0) })
    let shown = scene.readingOrder.compactMap { pictures[$0] }
    elements = elements.filter { pictures[$0.key] != nil }
    let list = shown.enumerated().map { index, picture in
      let element = elements[picture.id] ?? BoardImageElement(picture.id, in: self)
      elements[picture.id] = element
      element.setAccessibilityLabel("Image \(index + 1) of \(shown.count)")
      element.setAccessibilitySelected(board.selection.contains(picture.id))
      let frame = board.viewport.windowRect(of: picture.frame)
      element.setAccessibilityFrameInParentSpace(
        // The accessibility of macOS measures from the bottom left corner.
        CGRect(
          x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height))
      return element
    }
    setAccessibilityChildren(list)
    setAccessibilitySelectedChildren(list.filter { $0.isAccessibilitySelected() })
  }

  /// Chooses an image for somebody without a pointer, and gives the canvas the keys.
  fileprivate func select(_ id: BoardImage.ID) {
    unsafe window?.makeFirstResponder(self)
    board.select(id)
  }
}

/// One image, for VoiceOver.
final class BoardImageElement: NSAccessibilityElement {
  private let id: BoardImage.ID
  private weak var canvas: BoardCanvas?

  init(_ id: BoardImage.ID, in canvas: BoardCanvas) {
    self.id = id
    self.canvas = canvas
    super.init()
    setAccessibilityRole(.image)
    // Otherwise VoiceOver calls it dimmed.
    setAccessibilityEnabled(true)
    setAccessibilityParent(canvas)
  }

  // macOS calls these on the main thread, although it does not say so.

  /// The same as a click.
  override func accessibilityPerformPress() -> Bool {
    guard let canvas else { return false }
    MainActor.assumeIsolated { [id] in canvas.select(id) }
    return true
  }

  override func accessibilityPerformShowMenu() -> Bool {
    guard let canvas else { return false }
    let frame = accessibilityFrameInParentSpace()
    MainActor.assumeIsolated { [id] in
      canvas.select(id)
      canvas.makeMenu().popUp(
        positioning: nil, at: CGPoint(x: frame.midX, y: canvas.bounds.height - frame.midY),
        in: canvas)
    }
    return true
  }
}
