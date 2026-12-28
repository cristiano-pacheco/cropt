import CoreGraphics

/// What the user chose last for one kind of Annotation, for the next Editor. What was never chosen is
/// `nil`.
struct RememberedStyle: Codable, Equatable, Sendable {
  /// Only for a kind that does not share its colour.
  var color: AnnotationColor?
  /// A step and not a number of pixels, so it fits an image of any size.
  var step: MarkStep?
  /// The size of a font, which people know in points.
  var points: CGFloat?
  /// The title of the option for each `AnnotationChoice`, by its title.
  var choices: [String: String] = [:]
}

extension SettingKey where Value == [EditorTool.ID: RememberedStyle] {
  /// The style of each kind, by the name of its tool.
  fileprivate static var editorStyles: Self { Self("editorStyles", default: [:]) }
}

extension AppSettings {
  /// Makes every Editor start with `color`, also for the kinds that had another one.
  public func chooseEditorColor(_ color: AnnotationColor) {
    self[.editorColor] = color
    changeStyles { kind, style in if kind.ownColor == nil { style.color = nil } }
  }

  /// Makes every Editor start with `step`, also for the kinds that had another one.
  public func chooseEditorStep(_ step: MarkStep) {
    self[.editorStep] = step
    changeStyles { _, style in (style.step, style.points) = (nil, nil) }
  }

  private func changeStyles(_ body: (any Annotation.Type, inout RememberedStyle) -> Void) {
    var styles = self[.editorStyles]
    for tool in EditorTool.all {
      guard let kind = tool.kind, var style = styles[tool.id] else { continue }
      body(kind, &style)
      styles[tool.id] = style
    }
    self[.editorStyles] = styles
  }

  /// The remembered styles by kind.
  var rememberedStyles: [ObjectIdentifier: RememberedStyle] {
    let styles = self[.editorStyles]
    return EditorTool.all.reduce(into: [:]) { result, tool in
      if let kind = tool.kind { result[ObjectIdentifier(kind)] = styles[tool.id] }
    }
  }

  /// Remembers what is different in `new`, the style of the next Annotation of `kind`.
  func remember(
    _ new: AnnotationStyle, insteadOf old: AnnotationStyle, of kind: any Annotation.Type,
    scale: MarkScale
  ) {
    guard new != old, let tool = EditorTool.all.first(where: { $0.kind == kind }) else { return }
    var style = self[.editorStyles][tool.id] ?? RememberedStyle()
    let before = style
    if new.color != old.color {
      if kind.sharesColor { self[.editorColor] = new.color } else { style.color = new.color }
    }
    if new.thickness != old.thickness {
      if kind.controls.sizes?.isText == true {
        style.points = new.thickness / scale.pixelsPerPoint
      } else if let step = scale.step(new.thickness, of: kind) {
        style.step = step
      }
    }
    for choice in kind.controls.choices where new[choice] != old[choice] {
      style.choices[choice.title] = new[choice].title
    }
    if style != before { self[.editorStyles][tool.id] = style }
  }
}
