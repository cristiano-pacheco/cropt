import AppKit
import SwiftUI

/// The sizes of the interface, in points.
enum Metrics {
  static let barHeight: CGFloat = 52
  static let barMargin: CGFloat = 12
  /// The room for the buttons that close, minimise and enlarge a window.
  static let windowButtons: CGFloat = 98
  static let pillHeight: CGFloat = 28
  static let pillWidth: CGFloat = 62
  static let iconPillWidth: CGFloat = 40
  static let slotWidth: CGFloat = 48
  static let wideSlotWidth: CGFloat = 62
  static let tool = CGSize(width: 36, height: 28)
  static let focusRing: CGFloat = 2
  static let fieldRadius: CGFloat = 7
  static let popoverRadius: CGFloat = 12
  static let popoverPadding: CGFloat = 6
  static let rowHeight: CGFloat = 40
  static let rowRadius: CGFloat = 8
  static let swatch: CGFloat = 24
  static let thumbnailRadius: CGFloat = 14
  /// Around the place where the user can drop images.
  static let dropRadius: CGFloat = 20
  /// The line around a window that takes what the user holds over it.
  static let dropFrame: CGFloat = 3

  /// The only distances between things.
  enum Space {
    static let tiny: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let huge: CGFloat = 24
    static let vast: CGFloat = 32
  }
}

/// The fonts of the interface. All are the system font.
enum Typeface {
  /// Text that is not in a control.
  static var body: NSFont { .systemFont(ofSize: 13) }
  static var pill: NSFont { .systemFont(ofSize: 13, weight: .medium) }
  static var primaryPill: NSFont { .systemFont(ofSize: 13, weight: .semibold) }
  static var secondary: NSFont { .systemFont(ofSize: 12) }
  static var badge: NSFont { .systemFont(ofSize: 11, weight: .semibold) }
  /// Icons in the bars.
  static var barIcon: NSFont { .systemFont(ofSize: 13.5, weight: .medium) }
  /// Icons on a Thumbnail.
  static var thumbnailIcon: NSFont { .systemFont(ofSize: 12.5, weight: .semibold) }
  static var chevron: NSFont { .systemFont(ofSize: 9, weight: .semibold) }
  /// What an empty window says first, and the icon above it.
  static var emptyTitle: NSFont { .systemFont(ofSize: 17, weight: .semibold) }
  static var emptyIcon: NSFont { .systemFont(ofSize: 38) }
}

extension Font {
  /// The same font in SwiftUI, such as `.font(.design(Typeface.pill))`.
  static func design(_ font: NSFont) -> Font { Font(font as CTFont) }
}

/// A shadow, in points, with `y` downwards.
struct Elevation {
  let y: CGFloat
  let blur: CGFloat
  let opacity: Double

  static let pill = Self(y: 1, blur: 4, opacity: 0.13)
  /// Under the cards of the settings.
  static let card = Self(y: 1, blur: 3, opacity: 0.06)
  static let popover = Self(y: 6, blur: 20, opacity: 0.25)
  /// Under an image of the Board that the user holds over the others.
  static let lifted = Self(y: 14, blur: 48, opacity: 0.2)
  /// Under the image in the Editor.
  static let image = Self(y: 2, blur: 10, opacity: 0.18)

  /// For AppKit.
  var nsShadow: NSShadow {
    let shadow = NSShadow()
    // Down is negative, also in a view that measures from its top.
    shadow.shadowOffset = CGSize(width: 0, height: -y)
    shadow.shadowBlurRadius = blur
    shadow.shadowColor = DesignColor.shadow(opacity).nsColor
    return shadow
  }
}

extension View {
  func elevation(_ elevation: Elevation) -> some View {
    // SwiftUI measures the radius, and AppKit and design tools the whole blur.
    shadow(
      color: DesignColor.shadow(elevation.opacity).color, radius: elevation.blur / 2,
      y: elevation.y)
  }
}
