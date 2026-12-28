import CoreGraphics

extension SettingKey where Value == AnnotationColor {
  /// The colour of new Annotations when an Editor opens.
  public static var editorColor: Self {
    Self("editorColor", default: AnnotationStyle().color)
  }
}

extension SettingKey where Value == MarkStep {
  /// How large new Annotations are when an Editor opens, for an image of its size.
  public static var editorStep: Self { Self("editorStep", default: .medium) }
}

extension SettingKey where Value == Bool {
  /// Whether new Annotations have an outline and a shadow.
  public static var outlinesMarks: Self { Self("outlinesMarks", default: true) }
}

extension SettingKey where Value == EditorTool.ID {
  /// The name of the tool an Editor opens with. `editorStartingTool` gives the tool itself.
  fileprivate static var editorTool: Self { Self("editorTool", default: EditorTool.select.id) }
}

extension AppSettings {
  /// The tool an Editor opens with. A tool that this version does not have counts as never chosen.
  public var editorStartingTool: EditorTool {
    get {
      EditorTool.startingGroups.joined().first { $0.id == self[.editorTool] } ?? .select
    }
    set { self[.editorTool] = newValue.id }
  }

  /// The styles of new Annotations when an Editor opens on an image of `size` pixels.
  func editorStartingStyles(for size: CGSize, pixelsPerPoint: CGFloat) -> NewAnnotationStyles {
    NewAnnotationStyles(
      color: self[.editorColor], step: self[.editorStep], hasOutline: self[.outlinesMarks],
      scale: MarkScale(imageSize: size, pixelsPerPoint: pixelsPerPoint))
  }
}

extension EditorTool {
  /// The tools an Editor can open with, in the groups of the toolbar.
  public static let startingGroups = groups.map { $0.filter(\.canStart) }.filter { !$0.isEmpty }
}
