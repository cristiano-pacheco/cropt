extension EditorTool {
  /// Every tool, in the order of the toolbar, which separates the groups.
  public static let groups = [[crop], marking]

  /// Every tool, in the order of the toolbar.
  public static let all = groups.flatMap(\.self)

  /// The tools for what is on the image: first the one that arranges it.
  public static let marking = [
    select, rectangle, filledRectangle, ellipse, line, arrow, text, redaction, spotlight, counter,
    pencil, highlighter,
  ]
}
