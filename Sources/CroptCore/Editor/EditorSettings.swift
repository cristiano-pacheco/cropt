import CoreGraphics

extension SettingKey where Value == AnnotationColor {
  /// The colour of new Annotations when an Editor opens.
  public static var editorColor: Self {
    Self("editorColor", default: AnnotationStyle().color)
  }
}

extension SettingKey where Value == CGFloat {
  /// The thickness of new Annotations when an Editor opens, in pixels of the original image.
  public static var editorThickness: Self {
    Self("editorThickness", default: AnnotationStyle().thickness)
  }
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

  /// The style of new Annotations when an Editor opens. Kinds with their own style keep it.
  var editorStartingStyle: AnnotationStyle {
    AnnotationStyle(color: self[.editorColor], thickness: self[.editorThickness])
  }
}

extension EditorTool {
  /// The tools an Editor can open with, in the groups of the toolbar.
  public static let startingGroups = groups.map { $0.filter(\.canStart) }.filter { !$0.isEmpty }
}
