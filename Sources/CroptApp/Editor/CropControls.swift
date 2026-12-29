import CroptCore
import SwiftUI

/// What the top bar offers while the user crops: the proportions, the exact size and Reset.
struct CropControls: View {
  let editing: ImageEditing
  /// Gives the keyboard back to the image.
  let focusImage: () -> Void
  @State private var problem: String?

  var body: some View {
    HStack(spacing: 8) {
      ratioMenu
      IconPill(title: "Swap width and height", symbol: "rectangle.portrait.rotate") {
        editing.swapCropRatio()
      }
      .disabled(editing.content.cropRatio.swapped == nil)
      HStack(spacing: 6) {
        side("W", name: "Width", \.width) { editing.resizeCrop(toWidth: $0) }
        side("H", name: "Height", \.height) { editing.resizeCrop(toHeight: $0) }
          .padding(.leading, 6)
        Text("px").font(.design(Typeface.secondary)).foregroundStyle(DesignColor.textSecondary)
      }
      .padding(.leading, 12)
      Button("Reset") { editing.resetCrop() }
        .buttonStyle(linkStyle)
        .disabled(
          editing.content.crop == editing.renderer.imageBounds && editing.content.cropRatio == .free
        )
        .help("Show the whole image again")
        .padding(.leading, 2)
        .opacity(problem == nil ? 1 : 0)
        .accessibilityHidden(problem != nil)
        // In its place but not in its layout, so a long text moves nothing.
        .overlay(alignment: .leading) {
          if let problem {
            Text(problem)
              .font(.system(size: 12, weight: .medium))
              .foregroundStyle(DesignColor.danger)
              .fixedSize()
              .padding(.leading, 12)
              .frame(height: Metrics.pillHeight)

          }
        }
    }
    .fixedSize()
  }

  private var ratioMenu: some View {
    let chosen = editing.content.cropRatio
    return Slot(
      title: "Proportions", value: chosen.title, width: 92,
      menu: PopoverMenu(
        layout: .list(width: 124),
        options: CropRatio.allCases.map { ratio in
          PopoverMenu.Option(title: ratio.title, isChosen: ratio == chosen) {
            editing.chooseCropRatio(ratio)
          }
        })
    ) {
      Text(chosen.title).monospacedDigit()
    }
  }

  private var linkStyle: some ButtonStyle {
    StatefulButtonStyle { label, state in
      label
        .font(.design(Typeface.pill))
        .foregroundStyle(state == .disabled ? DesignColor.disabled : .accent)
        .padding(.horizontal, 10)
        .frame(height: Metrics.pillHeight)
        .background { Capsule(style: .circular).fill(state.overlay) }
    }
  }

  private func side(
    _ letter: String, name: String, _ length: KeyPath<CGSize, CGFloat>,
    resize: @escaping (Int) -> Bool
  ) -> some View {
    HStack(spacing: 6) {
      Text(letter)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(DesignColor.textSecondary)
        .accessibilityHidden(true)
      CropSizeField(
        name: name, value: Int(editing.content.crop.size[keyPath: length]),
        largest: Int(editing.largestCropSize[keyPath: length]), problem: $problem, resize: resize,
        focusImage: focusImage)
    }
  }
}

/// How to end the crop. It takes the place of what else ends the work on an image.
struct CropFinish: View {
  let editing: ImageEditing
  /// Gives the keyboard back to the image. A size that is still being typed counts then.
  let focusImage: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      PillButton(title: "Cancel", help: "Cancel (Esc)") {
        editing.cancelCrop()
        focusImage()
      }
      PillButton(title: "Apply", help: "Apply (Return)", isPrimary: true) {
        focusImage()
        editing.applyCrop()
      }
    }
    .fixedSize()
  }
}

/// One side of the crop, to read and to type.
private struct CropSizeField: View {
  let name: String
  let value: Int
  let largest: Int
  @Binding var problem: String?
  let resize: (Int) -> Bool
  let focusImage: () -> Void
  @State private var isWrong = false
  @State private var isFocused = false

  var body: some View {
    NumberField(name: name, value: value, isFocused: $isFocused, finish: finish)
      .designField(isWrong: isWrong, isFocused: isFocused)
      .frame(width: 72)
  }

  private func finish(_ end: NumberField.End) -> Bool {
    let isRight =
      switch end {
      case .entered(let text), .left(let text):
        Int(text.trimmingCharacters(in: .whitespaces)).map { $0 == value || resize($0) } ?? false
      case .cancelled: true
      }
    if case .left = end {
      show(isWrong: false)
    } else {
      show(isWrong: !isRight)
      if isRight { focusImage() }
    }
    return isRight
  }

  private func show(isWrong: Bool) {
    if isWrong {
      problem = "Only numbers, 1 to \(largest)"
    } else if self.isWrong {
      problem = nil
    }
    self.isWrong = isWrong
  }
}

/// A text field that says when and how the user leaves it. SwiftUI's own tells it only later, when
/// a drag on the image may already have started.
private struct NumberField: NSViewRepresentable {
  enum End {
    /// The user pressed Return.
    case entered(String)
    /// The keyboard went elsewhere.
    case left(String)
    /// The user pressed Escape.
    case cancelled
  }

  let name: String
  let value: Int
  @Binding var isFocused: Bool
  /// Returns whether the text was a possible size.
  let finish: (End) -> Bool

  func makeNSView(context: Context) -> Field {
    let field = Field()
    field.cell = CenteredCell(textCell: "")
    field.isEditable = true
    field.isSelectable = true
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.alignment = .right
    field.usesSingleLineMode = true
    field.cell?.isScrollable = true
    field.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
    field.textColor = DesignColor.text.nsColor
    field.setAccessibilityLabel(name)
    field.delegate = context.coordinator
    return field
  }

  func updateNSView(_ field: Field, context: Context) {
    context.coordinator.field = self
    // What the user is typing stays, until the crop changes in another way.
    guard context.coordinator.shown != value else { return }
    context.coordinator.shown = value
    field.stringValue = String(value)
  }

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  final class Field: NSTextField {
    /// Whether the click that comes now is the one that gave it the keyboard.
    private var isFirstClick = false

    override func becomeFirstResponder() -> Bool {
      let hasBecome = super.becomeFirstResponder()
      if hasBecome { (delegate as? Coordinator)?.focus(true) }
      isFirstClick = hasBecome
      return hasBecome
    }

    /// A click selects all of it, so the user can type at once.
    override func mouseDown(with event: NSEvent) {
      if isFirstClick { currentEditor()?.selectAll(nil) } else { super.mouseDown(with: event) }
      isFirstClick = false
    }
  }

  @MainActor
  final class Coordinator: NSObject, NSTextFieldDelegate {
    var field: NumberField
    var shown: Int?
    /// Whether the text was already dealt with, before the field lost the keyboard.
    private var isFinished = false

    init(_ field: NumberField) { self.field = field }

    func focus(_ isFocused: Bool) {
      isFinished = false
      field.isFocused = isFocused
    }

    func control(
      _ control: NSControl, textView: NSTextView, doCommandBy selector: Selector
    ) -> Bool {
      switch selector {
      case #selector(NSResponder.insertNewline):
        isFinished = true
        if !field.finish(.entered(textView.string)) { isFinished = false }
        return true
      case #selector(NSResponder.cancelOperation):
        control.stringValue = String(field.value)
        isFinished = true
        _ = field.finish(.cancelled)
        return true
      default:
        return false
      }
    }

    func controlTextDidEndEditing(_ notification: Notification) {
      guard let control = notification.object as? NSTextField else { return }
      if !isFinished, !field.finish(.left(control.stringValue)) {
        control.stringValue = String(field.value)
      }
      focus(false)
    }
  }
}

/// Keeps one line of text in the middle, from top to bottom.
private final class CenteredCell: NSTextFieldCell {
  override func drawingRect(forBounds rect: NSRect) -> NSRect {
    let area = super.drawingRect(forBounds: rect)
    let height = cellSize(forBounds: rect).height
    return CGRect(
      x: area.minX, y: rect.midY - height / 2, width: area.width, height: height)
  }

  override func select(
    withFrame rect: NSRect, in view: NSView, editor: NSText, delegate: Any?, start: Int, length: Int
  ) {
    super.select(
      withFrame: drawingRect(forBounds: rect), in: view, editor: editor, delegate: delegate,
      start: start, length: length)
  }

  override func edit(
    withFrame rect: NSRect, in view: NSView, editor: NSText, delegate: Any?, event: NSEvent?
  ) {
    super.edit(
      withFrame: drawingRect(forBounds: rect), in: view, editor: editor, delegate: delegate,
      event: event)
  }
}
