import CoreGraphics

/// How an Annotation looks.
public struct AnnotationStyle: Equatable, Sendable {
  /// The colour of all of it.
  public var color = AnnotationColor.red
  /// How thick its lines are, in pixels of the original image.
  public var thickness: CGFloat = 6
  /// How wide the outline is at least, in pixels of the original image. It comes with a soft shadow.
  /// `nil` draws neither.
  public var leastOutline: CGFloat? = 0.5
  /// What was chosen for each `AnnotationChoice`, when it is not the first option.
  private var chosen: [AnnotationChoice: AnnotationChoice.Option] = [:]

  /// The style before the user changes anything.
  public init() {}

  /// Makes a style without any choice made.
  init(color: AnnotationColor, thickness: CGFloat, leastOutline: CGFloat?) {
    self.color = color
    self.thickness = thickness
    self.leastOutline = leastOutline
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
  public init(red: Double, green: Double, blue: Double) {
    self.red = red
    self.green = green
    self.blue = blue
  }

  /// Makes a colour from the usual six digits, such as `0xF0342F`.
  private init(hex: Int) {
    self.init(
      red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }

  /// The colour to draw with. It hides everything beneath it.
  public var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }

  /// The colour Annotations start with.
  public static let red = Self(hex: 0xF0342F)
  /// The usual colour of a highlighter.
  static let yellow = Self(hex: 0xFFCC00)
  /// The usual colour to hide something with.
  public static let black = Self(red: 0, green: 0, blue: 0)
  /// The colour of the box behind a text.
  public static let white = Self(hex: 0xFFFFFF)

  /// The colours the toolbar offers, with the names the user reads.
  public static let palette: [(name: String, color: Self)] = [
    ("Red", .red),
    ("Orange", Self(hex: 0xFF8A00)),
    ("Yellow", .yellow),
    ("Green", Self(hex: 0x1FA851)),
    ("Blue", Self(hex: 0x1273FF)),
    ("Purple", Self(hex: 0x8A4DFF)),
    ("Pink", Self(hex: 0xF0468F)),
    ("Black", .black),
    ("Gray", Self(hex: 0x8E8E93)),
    ("White", .white),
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
    /// From small to large. They follow the size of the image, so only an Editor knows them.
    public var options: [Option] = []

    /// One size.
    public struct Option: Hashable, Sendable {
      /// The name the user reads.
      public let title: String
      /// In pixels of the original image.
      public let value: CGFloat
    }

    /// Whether they are sizes of a font, which people know in points.
    public let isText: Bool

    init(title: String, isText: Bool = false) {
      self.title = title
      self.isText = isText
    }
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
    hasColor: true, sizes: Sizes(title: "Thickness"))

  /// The same, and something more.
  func with(_ choice: AnnotationChoice) -> StyleControls {
    var controls = self
    controls.choices.append(choice)
    return controls
  }
}

/// The styles of the next Annotations. Each kind keeps its own size and choices, and most kinds
/// share the colour.
struct NewAnnotationStyles {
  let scale: MarkScale
  private let step: MarkStep
  private let startingColor: AnnotationColor
  private let hasOutline: Bool
  private var sharedColor: AnnotationColor
  /// What the user chose in earlier Editors.
  private let remembered: [ObjectIdentifier: RememberedStyle]
  private var changed: [ObjectIdentifier: AnnotationStyle] = [:]

  init(
    color: AnnotationColor, step: MarkStep, hasOutline: Bool,
    remembered: [ObjectIdentifier: RememberedStyle] = [:], scale: MarkScale
  ) {
    self.remembered = remembered
    startingColor = color
    sharedColor = color
    self.step = step
    self.hasOutline = hasOutline
    self.scale = scale
  }

  /// The sizes to offer for `kind`.
  func sizes(of kind: any Annotation.Type) -> [StyleControls.Sizes.Option] {
    kind.controls.sizes?.isText == true
      ? scale.fontSizes(startingWith: start(of: kind).thickness) : scale.sizes(of: kind)
  }

  /// The style of the next Annotation of `kind`. Without a kind, only the colour means something.
  subscript(kind: (any Annotation.Type)?) -> AnnotationStyle {
    get {
      guard let kind else {
        return AnnotationStyle(color: sharedColor, thickness: 1, leastOutline: nil)
      }
      var style = changed[ObjectIdentifier(kind)] ?? start(of: kind)
      if kind.sharesColor { style.color = sharedColor }
      return style
    }
    set {
      guard let kind else { return }
      changed[ObjectIdentifier(kind)] = newValue
      if kind.sharesColor { sharedColor = newValue.color }
    }
  }

  /// The style of `kind` before the user changes it in this Editor.
  private func start(of kind: any Annotation.Type) -> AnnotationStyle {
    let last = remembered[ObjectIdentifier(kind)] ?? RememberedStyle()
    var style = AnnotationStyle(
      color: last.color ?? kind.ownColor ?? startingColor,
      thickness: last.points.map { max(1, ($0 * scale.pixelsPerPoint).rounded()) }
        ?? scale.pixels(last.step ?? step, of: kind),
      leastOutline: hasOutline ? scale.pixelsPerPoint / 2 : nil)
    for choice in kind.controls.choices {
      if let option = choice.options.first(where: { $0.title == last.choices[choice.title] }) {
        style[choice] = option
      }
    }
    return style
  }
}
