import Foundation

/// The name of an exported file, made from the pattern the user wrote or the name the user gave.
struct FileName: Equatable, Sendable {
  /// The name without number, suffix and extension.
  let base: String
  /// What comes right before the extension, such as `@2x`. Often empty.
  private let suffix: String
  private let fileExtension: String

  /// Removes everything from `text` that could leave the folder or hide what the file is.
  init(_ text: String, suffix: String = "", fileExtension: String) {
    let name = Self.safe(text)
    // The user may have written the suffix too.
    let writesSuffix = !suffix.isEmpty && name.lowercased().hasSuffix(suffix.lowercased())
    let base = writesSuffix ? String(name.dropLast(suffix.count)) : name
    self.base = base.isEmpty ? Self.fallback : base
    self.suffix = suffix
    self.fileExtension = fileExtension
  }

  /// Fills in `pattern` with the date and time.
  static func fill(_ pattern: String, date: Date, timeZone: TimeZone) -> String {
    let style = Date.ISO8601FormatStyle(timeZone: timeZone)
    let time = date.formatted(style.time(includingFractionalSeconds: false))
    return
      pattern
      .replacing("{date}", with: date.formatted(style.year().month().day()))
      .replacing("{time}", with: time.replacing(":", with: "."))
  }

  /// The name for the first file, the second one with the same name, and so on: `A.png`, `A 2.png`.
  func numbered(_ number: Int) -> String {
    let number = number == 1 ? "" : " \(number)"
    return "\(base)\(number)\(suffix).\(fileExtension)"
  }

  /// The name for text that has nothing a name can keep.
  private static let fallback = "Cropt"

  private static func safe(_ text: String) -> String {
    var name = ""
    for scalar in text.unicodeScalars {
      switch scalar {
      case "/", ":":  // Both separate folders on a Mac: Finder shows `:` as `/`.
        name.append("-")
      case "\u{200D}":  // Joins emoji such as 👩‍💻.
        name.unicodeScalars.append(scalar)
      default:
        switch scalar.properties.generalCategory {
        // Control characters, line breaks, and invisible ones that can disguise a name.
        case .control, .format, .lineSeparator, .paragraphSeparator: continue
        default: name.unicodeScalars.append(scalar)
        }
      }
    }
    // A name that starts with a dot is hidden in Finder.
    name = String(name.drop { $0 == "." || $0.isWhitespace })
    name = shortened(name)
    while name.last?.isWhitespace == true { name.removeLast() }
    return name.isEmpty ? fallback : name
  }

  /// Cuts whole characters from the end. macOS accepts 255 bytes, and the number, suffix and
  /// extension need some of them.
  private static func shortened(_ name: String) -> String {
    var bytes = 0
    return String(
      name.prefix { character in
        bytes += character.utf8.count
        return bytes <= 200
      })
  }
}
