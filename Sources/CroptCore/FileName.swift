import Foundation

/// The name of an exported file, made from the pattern the user wrote.
struct FileName: Equatable, Sendable {
  private let base: String
  private let fileExtension: String

  /// Fills in `pattern` and removes everything that could leave the folder or hide what the file
  /// is.
  init(pattern: String, date: Date, timeZone: TimeZone, fileExtension: String) {
    let style = Date.ISO8601FormatStyle(timeZone: timeZone)
    let time = date.formatted(style.time(includingFractionalSeconds: false))
    let text =
      pattern
      .replacing("{date}", with: date.formatted(style.year().month().day()))
      .replacing("{time}", with: time.replacing(":", with: "."))
    self.base = Self.safe(text)
    self.fileExtension = fileExtension
  }

  /// The name for the first file, the second one with the same name, and so on: `A.png`, `A 2.png`.
  func numbered(_ number: Int) -> String {
    number == 1 ? "\(base).\(fileExtension)" : "\(base) \(number).\(fileExtension)"
  }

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
    return name.isEmpty ? "Cropt" : name
  }

  /// Cuts whole characters from the end. macOS accepts 255 bytes, and the number and extension
  /// need some of them.
  private static func shortened(_ name: String) -> String {
    var bytes = 0
    return String(
      name.prefix { character in
        bytes += character.utf8.count
        return bytes <= 200
      })
  }
}
