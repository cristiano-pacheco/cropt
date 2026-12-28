import CroptCore
import SwiftUI

/// What the top bar offers while the user crops: the proportions, the exact size and Reset.
struct CropControls: View {
  let editor: Editor
  /// Gives the keyboard back to the image.
  let focusImage: () -> Void
  @State private var problem: String?

  var body: some View {
    HStack(spacing: 8) {
      ratioMenu
      Button {
        editor.swapCropRatio()
      } label: {
        Image(systemName: "rectangle.portrait.rotate")
          .font(.system(size: 14, weight: .medium))
          .frame(width: 40)
      }
      .buttonStyle(CropPill())
      .disabled(editor.content.cropRatio.swapped == nil)
      .help("Swap width and height")
      .accessibilityLabel("Swap width and height")
      HStack(spacing: 6) {
        side("W", name: "Width", \.width) { editor.resizeCrop(toWidth: $0) }
        side("H", name: "Height", \.height) { editor.resizeCrop(toHeight: $0) }
          .padding(.leading, 6)
        Text("px").font(.system(size: 12)).foregroundStyle(CropColors.secondary)
      }
      .padding(.leading, 12)
      if let problem {
        Text(problem)
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(CropColors.danger)
          .padding(.leading, 10)
      } else {
        Button("Reset") { editor.resetCrop() }
          .buttonStyle(CropLink())
          .disabled(
            editor.content.crop == editor.renderer.imageBounds && editor.content.cropRatio == .free
          )
          .help("Show the whole image again")
          .padding(.leading, 2)
      }
    }
    .fixedSize()
  }

  private var ratioMenu: some View {
    Menu {
      ForEach(CropRatio.allCases) { ratio in
        Toggle(
          ratio.title,
          isOn: Binding(
            get: { editor.content.cropRatio == ratio }, set: { _ in editor.chooseCropRatio(ratio) })
        )
      }
    } label: {
      HStack(spacing: 6) {
        Text(editor.content.cropRatio.title)
        Spacer(minLength: 0)
        Image(systemName: "chevron.down")
          .font(.system(size: 9, weight: .semibold))
          .foregroundStyle(CropColors.secondary)
      }
      .padding(.horizontal, 14)
      .frame(width: 96)
    }
    .menuStyle(.button)
    .menuIndicator(.hidden)
    .buttonStyle(CropPill())
    .help("Proportions of the crop")
    .accessibilityLabel("Proportions")
    .accessibilityValue(editor.content.cropRatio.title)
  }

  private func side(
    _ letter: String, name: String, _ length: KeyPath<CGSize, CGFloat>,
    resize: @escaping (Int) -> Bool
  ) -> some View {
    HStack(spacing: 6) {
      Text(letter)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(CropColors.secondary)
        .accessibilityHidden(true)
      CropSizeField(
        name: name, value: Int(editor.content.crop.size[keyPath: length]),
        largest: Int(editor.largestCropSize[keyPath: length]), problem: $problem, resize: resize,
        focusImage: focusImage)
    }
  }
}

/// How to end the crop. It takes the place of what else ends the work on an image.
struct CropFinish: View {
  let editor: Editor
  /// Gives the keyboard back to the image. A size that is still being typed counts then.
  let focusImage: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      Button {
        editor.cancelCrop()
        focusImage()
      } label: {
        Text("Cancel").padding(.horizontal, 14)
      }
      .buttonStyle(CropPill())
      .help("Cancel (Esc)")
      .accessibilityLabel("Cancel")
      Button {
        focusImage()
        editor.applyCrop()
      } label: {
        Text("Apply").padding(.horizontal, 15)
      }
      .buttonStyle(CropPill(isPrimary: true))
      .help("Apply (Return)")
      .accessibilityLabel("Apply")
    }
    .fixedSize()
  }
}

/// The colours of section D2 of the design that cropping needs.
private enum CropColors {
  static let text = Color(red: 0.114, green: 0.114, blue: 0.122)
  static let secondary = Color(red: 0.361, green: 0.361, blue: 0.388)
  static let accent = Color(red: 0.043, green: 0.388, blue: 0.898)
  static let accentHover = Color(red: 0.039, green: 0.345, blue: 0.8)
  static let accentPressed = Color(red: 0.031, green: 0.29, blue: 0.675)
  static let disabled = Color(red: 0.663, green: 0.671, blue: 0.698)
  static let fieldEdge = Color(red: 0.725, green: 0.737, blue: 0.769)
  static let danger = Color(red: 0.776, green: 0.157, blue: 0.157)
}

/// A round button of 28 points.
private struct CropPill: ButtonStyle {
  var isPrimary = false
  @Environment(\.isEnabled) private var isEnabled
  @State private var isHovered = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 13, weight: isPrimary ? .semibold : .medium))
      .foregroundStyle(
        isPrimary ? .white : (isEnabled ? CropColors.text : CropColors.disabled)
      )
      .frame(height: 28)
      .background {
        Capsule()
          .fill(fill(isPressed: configuration.isPressed))
          .strokeBorder(.black.opacity(isPrimary ? 0 : 0.09), lineWidth: 0.5)
          .shadow(color: .black.opacity(0.13), radius: 2, y: 1)
      }
      .contentShape(Capsule())
      .onHover { isHovered = $0 }
  }

  private func fill(isPressed: Bool) -> Color {
    guard isEnabled else { return isPrimary ? CropColors.accent.opacity(0.4) : .white }
    if isPrimary {
      return isPressed
        ? CropColors.accentPressed : (isHovered ? CropColors.accentHover : CropColors.accent)
    }
    return Color(white: isPressed ? 0.88 : (isHovered ? 0.94 : 1))
  }
}

/// A button that is only a word.
private struct CropLink: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  @State private var isHovered = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 13, weight: .medium))
      .foregroundStyle(isEnabled ? CropColors.accent : CropColors.disabled)
      .padding(.horizontal, 10)
      .frame(height: 28)
      .background(
        .black.opacity(isEnabled ? (configuration.isPressed ? 0.12 : (isHovered ? 0.06 : 0)) : 0),
        in: Capsule()
      )
      .contentShape(Capsule())
      .onHover { isHovered = $0 }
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
  @State private var isHovered = false

  var body: some View {
    NumberField(name: name, value: value, isFocused: $isFocused, finish: finish)
      .padding(.horizontal, 8)
      .frame(width: 64, height: 28)
      .background(.white, in: shape)
      .overlay {
        shape.strokeBorder(
          isWrong ? CropColors.danger : (isHovered ? CropColors.secondary : CropColors.fieldEdge),
          lineWidth: isWrong ? 1.5 : 1)
      }
      .overlay {
        if isFocused, !isWrong {
          RoundedRectangle(cornerRadius: 10)
            .strokeBorder(CropColors.accent, lineWidth: 2)
            .padding(-3)
        }
      }
      .onHover { isHovered = $0 }
  }

  private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 7) }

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
      problem = "Only whole numbers, 1 to \(largest)"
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
    field.textColor = NSColor(CropColors.text)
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
    override func becomeFirstResponder() -> Bool {
      let hasBecome = super.becomeFirstResponder()
      if hasBecome { (delegate as? Coordinator)?.focus(true) }
      return hasBecome
    }

    /// A click selects all of it, so the user can type at once.
    override func mouseDown(with event: NSEvent) {
      let wasEditing = currentEditor() != nil
      super.mouseDown(with: event)
      if !wasEditing { currentEditor()?.selectAll(nil) }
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
