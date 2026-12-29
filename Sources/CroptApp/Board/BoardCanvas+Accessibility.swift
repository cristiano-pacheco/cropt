import AppKit
import CroptCore

/// What VoiceOver finds on the Board. Layers say nothing by themselves.
extension BoardCanvas {
  /// One element for each image, in reading order, and after it one for each Annotation on it.
  func updateElements(of scene: BoardScene) {
    let pictures = Dictionary(uniqueKeysWithValues: scene.pictures.map { ($0.id, $0) })
    let shown = scene.readingOrder.compactMap { pictures[$0] }
    let old = elements
    elements = [:]
    func element(
      _ subject: BoardElement.Subject, _ label: String, at frame: CGRect, isSelected: Bool
    ) -> BoardElement {
      let element = old[subject] ?? BoardElement(subject, in: self)
      elements[subject] = element
      element.setAccessibilityLabel(label)
      element.setAccessibilitySelected(isSelected)
      let frame = board.viewport.windowRect(of: frame)
      element.setAccessibilityFrameInParentSpace(
        // The accessibility of macOS measures from the bottom left corner.
        CGRect(
          x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height))
      return element
    }
    let chosen = board.tools.selectedAnnotation?.id
    let list = shown.enumerated().flatMap { index, picture in
      [
        element(
          .image(picture.id), "Image \(index + 1) of \(shown.count)", at: picture.frame,
          isSelected: board.selection.contains(picture.id))
      ]
        + picture.image.content.annotations.map {
          element(
            .annotation($0.id), "\($0.spokenName) on image \(index + 1)",
            at: picture.frame(of: $0.selectionFrame ?? $0.bounds), isSelected: $0.id == chosen)
        }
    }
    setAccessibilityChildren(list + [typing.view].compactMap(\.self))
    setAccessibilitySelectedChildren(list.filter { $0.isAccessibilitySelected() })
  }

  /// Chooses something for somebody without a pointer, and gives the canvas the keys.
  fileprivate func select(_ subject: BoardElement.Subject) {
    unsafe window?.makeFirstResponder(self)
    switch subject {
    case .image(let id): board.select(id)
    case .annotation(let id): board.selectAnnotation(id)
    }
    showTyping()
  }
}

/// One image or one Annotation, for VoiceOver.
final class BoardElement: NSAccessibilityElement {
  /// What it stands for.
  enum Subject: Hashable {
    case image(BoardImage.ID)
    case annotation(AnnotationID)
  }

  private let subject: Subject
  private weak var canvas: BoardCanvas?

  init(_ subject: Subject, in canvas: BoardCanvas) {
    self.subject = subject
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
    MainActor.assumeIsolated { [subject] in canvas.select(subject) }
    return true
  }

  override func accessibilityPerformShowMenu() -> Bool {
    guard let canvas else { return false }
    let frame = accessibilityFrameInParentSpace()
    MainActor.assumeIsolated { [subject] in
      canvas.select(subject)
      canvas.makeMenu().popUp(
        positioning: nil, at: CGPoint(x: frame.midX, y: canvas.bounds.height - frame.midY),
        in: canvas)
    }
    return true
  }
}
