import CoreGraphics

extension SettingKey where Value == AnnotationColor {
  /// The colour of new Annotations when an Editor opens. It follows what the user chooses in an
  /// Editor.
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
  /// The name of the tool every Editor opens with, or nothing for the last one.
  fileprivate static var editorTool: Self { Self("editorTool", default: "") }
  /// The name of the tool that the user chose last.
  fileprivate static var lastEditorTool: Self {
    Self("lastEditorTool", default: EditorTool.arrow.id)
  }
}

extension AppSettings {
  /// The tool every Editor opens with, or `nil` for the one that was used last. A tool that this
  /// version does not have counts as never chosen.
  public var editorFixedTool: EditorTool? {
    get { startingTool(self[.editorTool]) }
    set { self[.editorTool] = newValue?.id ?? "" }
  }

  /// The tool the next Editor opens with.
  public var editorStartingTool: EditorTool {
    editorFixedTool ?? startingTool(self[.lastEditorTool]) ?? .arrow
  }

  private func startingTool(_ id: EditorTool.ID) -> EditorTool? {
    EditorTool.startingGroups.joined().first { $0.id == id }
  }

  /// Remembers `tool` for the next Editor.
  func remember(_ tool: EditorTool) {
    if self[.lastEditorTool] != tool.id { self[.lastEditorTool] = tool.id }
  }

  /// The styles of new Annotations when an Editor opens on an image of `size` pixels.
  func editorStartingStyles(for size: CGSize, pixelsPerPoint: CGFloat) -> NewAnnotationStyles {
    startingStyles(at: MarkScale(imageSize: size, pixelsPerPoint: pixelsPerPoint))
  }

  /// The styles of new Annotations with these sizes.
  func startingStyles(at scale: MarkScale) -> NewAnnotationStyles {
    NewAnnotationStyles(
      color: self[.editorColor], step: self[.editorStep], hasOutline: self[.outlinesMarks],
      remembered: rememberedStyles,
      scale: scale)
  }
}

extension EditorTool {
  /// The tools an Editor can open with, in the groups of the toolbar.
  public static let startingGroups = groups.map { $0.filter(\.canStart) }.filter { !$0.isEmpty }
}
