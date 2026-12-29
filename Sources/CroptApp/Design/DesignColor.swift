import AppKit
import CroptCore
import SwiftUI

/// Every colour of Cropt's own interface, in sRGB.
///
/// They never follow the theme of macOS: every window is light with dark text. SwiftUI takes them
/// directly, as in `.foregroundStyle(DesignColor.text)`, and AppKit through `nsColor`.
struct DesignColor: ShapeStyle, Equatable {
  /// `0xRRGGBB`.
  private let hex: Int
  private let opacity: Double

  private init(_ hex: Int, opacity: Double = 1) {
    self.hex = hex
    self.opacity = opacity
  }

  private func part(_ shift: Int) -> Double { Double(hex >> shift & 0xFF) / 255 }

  var color: Color {
    Color(.sRGB, red: part(16), green: part(8), blue: part(0), opacity: opacity)
  }
  var nsColor: NSColor {
    NSColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: opacity)
  }
  /// The same colour for a drawing of CroptCore.
  var annotationColor: AnnotationColor {
    AnnotationColor(red: part(16), green: part(8), blue: part(0))
  }
  func resolve(in environment: EnvironmentValues) -> Color.Resolved {
    color.resolve(in: environment)
  }

  // MARK: Content

  /// Text and icons.
  static let text = Self(0x1D1D1F)
  /// Labels, chevrons and sizes.
  static let textSecondary = Self(0x5C5C63)
  /// What cannot be used now.
  static let disabled = Self(0xA9ABB2)
  /// Text and icons on `accent`.
  static let onAccent = Self(0xFFFFFF)
  /// A tick after something worked.
  static let success = Self(0x1B7F3B)
  /// Text of what destroys something, and of a wrong value.
  static let danger = Self(0xC62828)
  /// Behind a message that asks the user to do something else.
  static let warningTint = Self(0xFFE9B3)

  // MARK: Accent

  /// The main button, the chosen tool, links and handles.
  static let accent = Self(0x0B63E5)
  static let accentHover = Self(0x0A58CC)
  static let accentPressed = Self(0x084AAC)
  static let accentDisabled = Self(0x0B63E5, opacity: 0.4)
  /// Behind the chosen row of a popover.
  static let accentTint = Self(0xDCE8FD)

  /// Around what the pointer is over, when a click would choose it.
  static let accentHint = Self(0x0B63E5, opacity: 0.45)
  /// Inside the area that a drag over an empty surface draws.
  static let accentArea = Self(0x0B63E5, opacity: 0.1)
  /// Beside a line in `accent`, so it shows on every image.
  static let accentHalo = Self(0xFFFFFF, opacity: 0.85)

  // MARK: Snapping

  /// The lines that show what a dragged image lines up with. Not the blue of the selection, so the
  /// two are easy to tell apart.
  static let guide = Self(0xE61C6B)

  // MARK: Surfaces

  /// The bars above and below the image.
  static let bar = Self(0xFCFCFD)
  /// Around the image.
  static let canvas = Self(0xF3F4F6)
  /// Pills, popovers and fields.
  static let surface = Self(0xFFFFFF)
  /// The capsule behind the tools.
  static let group = Self(0xEBECEF)
  /// Around a tiny image in a Thumbnail.
  static let emptyPicture = Self(0xEDEFF3)

  // MARK: Lines

  static let separator = Self(0xDADCE1)
  /// Between tools.
  static let groupSeparator = Self(0xD0D2D8)
  static let fieldEdge = Self(0xB9BCC4)
  static let fieldEdgeHover = Self(0x8A8D96)
  /// Every edge and separator while Increase Contrast is on.
  static let strongEdge = Self(0x6E7078)
  static let pillEdge = Self(0x000000, opacity: 0.09)
  /// Every other square of what stands for "transparent". The rest are `surface`.
  static let checker = Self(0xDFE1E6)
  /// Around popovers and around the image.
  static let surfaceEdge = Self(0x000000, opacity: 0.12)
  static let swatchEdge = Self(0x000000, opacity: 0.2)

  // MARK: What lies over a control

  static let none = Self(0x000000, opacity: 0)
  static let hover = Self(0x000000, opacity: 0.06)
  static let pressed = Self(0x000000, opacity: 0.12)
  static let toolHover = Self(0x000000, opacity: 0.08)
  static let toolPressed = Self(0x000000, opacity: 0.14)

  // MARK: Over the screen

  /// What the user does not select.
  static let screenShade = Self(0x000000, opacity: 0.35)
  /// Beside the white edge of an area, so it shows on a white screen.
  static let selectionShadow = Self(0x000000, opacity: 0.4)
  /// Over the window that a click would capture.
  static let windowTint = Self(0x0B63E5, opacity: 0.2)

  static func shadow(_ opacity: Double) -> Self { Self(0x000000, opacity: opacity) }
}
