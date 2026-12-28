import CoreGraphics

/// How an Annotation looks.
public struct AnnotationStyle: Equatable, Sendable {
  /// The colour of all of it.
  public var color = AnnotationColor.red
  /// How thick its lines are, in pixels of the original image.
  public var thickness: CGFloat = 6
  /// What was chosen for each `AnnotationChoice`, when it is not the first option.
  private var chosen: [AnnotationChoice: AnnotationChoice.Option] = [:]

  /// The style before the user changes anything.
  public init() {}

  /// Makes a style for a kind that needs its own.
  init(color: AnnotationColor, thickness: CGFloat) {
    self.color = color
    self.thickness = thickness
  }

  /// What the user chose for `choice`.
  public subscript(choice: AnnotationChoice) -> AnnotationChoice.Option {
    get { chosen[choice] ?? choice.standard }
    set { chosen[choice] = newValue == choice.standard ? nil : newValue }
  }
}

/// An opaque colour, in sRGB.
public struct AnnotationColor: Hashable, Codable, Sendable {
  /// From 0 to 1.
  public let red, green, blue: Double

  /// Makes a colour from parts between 0 and 1.
  init(red: Double, green: Double, blue: Double) {
    self.red = red
    self.green = green
    self.blue = blue
  }

  /// The colour to draw with. It hides everything beneath it.
  public var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }

  /// The colour Annotations start with.
  public static let red = Self(red: 0.90, green: 0.16, blue: 0.16)
  /// The usual colour of a highlighter.
  static let yellow = Self(red: 1, green: 0.84, blue: 0)
  /// The usual colour to hide something with.
  public static let black = Self(red: 0, green: 0, blue: 0)

  /// The colours the toolbar offers, with the names the user reads.
  public static let palette: [(name: String, color: Self)] = [
    ("Red", .red),
    ("Orange", Self(red: 0.98, green: 0.52, blue: 0.07)),
    ("Yellow", .yellow),
    ("Green", Self(red: 0.13, green: 0.65, blue: 0.29)),
    ("Blue", Self(red: 0.09, green: 0.45, blue: 0.92)),
    ("Purple", Self(red: 0.55, green: 0.27, blue: 0.85)),
    ("Pink", Self(red: 0.93, green: 0.29, blue: 0.60)),
    ("Black", .black),
    ("Gray", Self(red: 0.5, green: 0.5, blue: 0.5)),
    ("White", Self(red: 1, green: 1, blue: 1)),
  ]
}

/// One thing about a kind of Annotation that has a few fixed options, such as outlined or filled.
///
/// Write the options beside the kind, and add the choice to its `controls`. The toolbar shows it
/// without knowing it.
public struct AnnotationChoice: Hashable, Sendable {
  /// One of the options.
  public struct Option: Hashable, Sendable {
    /// The name the user reads.
    public let title: String
    /// The name of the SF Symbol on its button.
    public let symbol: String
    /// Whether `AnnotationStyle.thickness` still changes anything once this is chosen.
    var usesSizes = true
  }

  /// The name the user reads.
  public let title: String
  /// Every option, from left to right.
  public let options: [Option]
  /// The option before the user chooses.
  let standard: Option
  /// Whether it says how much, as a size does. The toolbar shows it where other kinds have their
  /// size.
  let isSize: Bool

  /// Offers `standard` first, and then `others`.
  init(title: String, standard: Option, others: [Option], isSize: Bool = false) {
    self.isSize = isSize
    self.title = title
    self.standard = standard
    options = [standard] + others
  }
}

/// What the toolbar offers for one kind of Annotation.
public struct StyleControls: Sendable {
  /// The sizes to choose from.
  public struct Sizes: Sendable {
    /// The name the user reads, such as "Thickness".
    public let title: String
    /// In pixels of the original image, from small to large.
    public let values: [CGFloat]
  }

  /// Whether the colour can be changed.
  public var hasColor = false
  /// The choices for `AnnotationStyle.thickness`, or `nil` when it cannot be changed.
  public var sizes: Sizes?
  /// Anything else.
  public var choices: [AnnotationChoice] = []
  /// What the user should know before using this kind.
  public var advice: Advice?

  /// A short tip that leads to a better tool.
  public struct Advice: Sendable {
    /// What the user reads.
    public let text: String
    /// What a click on the text chooses.
    public let tool: EditorTool
  }

  /// The choice that takes the place of `sizes`, or `nil`.
  public var sizeChoice: AnnotationChoice? { choices.first(where: \.isSize) }
  /// The choice of what it looks like, or `nil`.
  public var formChoice: AnnotationChoice? { choices.first { !$0.isSize } }

  /// Whether one of `sizes` would change an Annotation that has `style`.
  public func offersSizes(for style: AnnotationStyle) -> Bool {
    sizes != nil && choices.allSatisfy { style[$0].usesSizes }
  }

  /// Nothing can be changed.
  public static let none = StyleControls()

  /// Colour and thickness, as most kinds have.
  public static let colorAndThickness = StyleControls(
    hasColor: true, sizes: Sizes(title: "Thickness", values: [2, 4, 6, 10, 16, 24]))

  /// The same, and something more.
  func with(_ choice: AnnotationChoice) -> StyleControls {
    var controls = self
    controls.choices.append(choice)
    return controls
  }
}

/// The styles of the next Annotations: one that most kinds share, and one for each kind that has
/// its own.
struct NewAnnotationStyles {
  /// The colour the Editor started with.
  private let startingColor: AnnotationColor
  private var shared: AnnotationStyle
  private var own: [ObjectIdentifier: AnnotationStyle] = [:]

  init(shared: AnnotationStyle) {
    startingColor = shared.color
    self.shared = shared
  }

  /// What a kind starts with when it does not share the style of the others, or `nil`.
  private func ownStyle(of kind: (any Annotation.Type)?) -> AnnotationStyle? {
    kind?.ownStyle ?? kind?.ownSize.map { AnnotationStyle(color: startingColor, thickness: $0) }
  }

  subscript(kind: (any Annotation.Type)?) -> AnnotationStyle {
    get {
      guard let kind, let standard = ownStyle(of: kind) else { return shared }
      return own[ObjectIdentifier(kind)] ?? standard
    }
    set {
      if let kind, ownStyle(of: kind) != nil {
        own[ObjectIdentifier(kind)] = newValue
      } else {
        shared = newValue
      }
    }
  }
}
