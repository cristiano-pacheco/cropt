extension EditorTool {
  /// Every tool, in the order of the toolbar, which separates the groups.
  public static let groups = [arranging, shapes, writing, marking, hiding].filter { !$0.isEmpty }

  /// Every tool, in the order of the toolbar.
  public static let all = groups.flatMap(\.self)

  /// Tools that choose and arrange what is there.
  private static let arranging = [select, crop]

  /// Tools that point at things and frame them.
  private static let shapes = [arrow, line, rectangle, ellipse]

  /// Tools that explain: text and Counter.
  private static let writing: [EditorTool] = []

  /// Tools that draw attention: pencil, highlighter and Spotlight.
  private static let marking = [pencil, highlighter, spotlight]

  /// Tools that hide: Redaction.
  private static let hiding: [EditorTool] = []
}
