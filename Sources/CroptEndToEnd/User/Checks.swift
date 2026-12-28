import Foundation

/// What went wrong in a scenario, in words that say what to look at.
struct Failure: Error {
  let message: String
  let place: String

  init(_ message: String, file: String = #fileID, line: Int = #line) {
    self.message = message
    place = "\(file.split(separator: "/").last ?? ""):\(line)"
  }
}

/// Stops the scenario unless `isTrue`. `what` says what should be true.
func check(
  _ isTrue: Bool, _ what: String, file: String = #fileID, line: Int = #line
) throws {
  if !isTrue { throw Failure("not true: \(what)", file: file, line: line) }
}

/// Stops the scenario unless `value` is `wanted`.
func check<Value: Equatable>(
  _ value: Value?, is wanted: Value, _ what: String, file: String = #fileID, line: Int = #line
) throws {
  if value != wanted {
    let value = value.map { "\($0)" } ?? "missing"
    throw Failure("\(what) should be \(wanted) but is \(value)", file: file, line: line)
  }
}

/// Stops the scenario unless every pixel of `picture` is as in `wanted`, and keeps both pictures.
@MainActor
func check(
  _ picture: Picture?, is wanted: Picture, _ what: String, file: String = #fileID,
  line: Int = #line
) throws {
  guard let picture else {
    throw Failure("there is no image: \(what)", file: file, line: line)
  }
  func fail(_ message: String) throws {
    let folder = Evidence.save(["actual": picture, "wanted": wanted])
    throw Failure("\(what) \(message). Compare \(folder)", file: file, line: line)
  }
  let (size, wantedSize) = [picture, wanted].map { "\($0.width) × \($0.height)" }.pair
  if size != wantedSize { try fail("should be \(wantedSize) pixels but is \(size)") }
  if let (area, count) = picture.difference(from: wanted) {
    let place = [area.minX, area.minY, area.width, area.height].map { String(Int($0)) }
    try fail(
      "differs in \(count) pixels, all inside x \(place[0]), y \(place[1]), "
        + "\(place[2]) × \(place[3])")
  }
}

extension Array {
  fileprivate var pair: (Element, Element) { (self[0], self[1]) }
}

/// Files that help to understand a failure. The CI keeps them.
@MainActor
enum Evidence {
  static var folder = URL(filePath: NSTemporaryDirectory())

  /// Keeps numbers that somebody wants to read, for `--keep`.
  static func save(_ text: String, as name: String) {
    try? Data(text.utf8).write(to: folder.appending(component: "\(name).txt"))
  }

  /// Writes `pictures` under their names. Returns where they are.
  @discardableResult
  static func save(_ pictures: [String: Picture]) -> String {
    do {
      for (name, picture) in pictures {
        try picture.write(to: folder.appending(component: "\(name).png"))
      }
      return folder.path(percentEncoded: false)
    } catch {
      return "nothing: the pictures could not be written (\(error))"
    }
  }
}
