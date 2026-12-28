import Foundation

/// What the arguments of the program ask for.
struct Options {
  enum Command {
    case help
    case list
    case runAll
    /// Only the runner uses this one.
    case runOne(Scenario)
    /// Only a scenario with real focus uses this one.
    case beAnotherApp
  }

  static let help = """
    usage: scripts/e2e.sh [filter] [options]

      filter          only scenarios with this in their name
      --scale 1|2     only one scale. Otherwise both
      --rounds N      run everything N times
      --real-focus    the scenarios that show windows and take the keyboard. Do not use the
                      Mac meanwhile
      --keep          keep the pictures in .build/e2e also when nothing fails
      --list          show the names
      --approve [picture ...]
                      accept how Cropt looks now, for all pictures or only for those named, such
                      as editor/arrow or editor. Look at each one before you commit it
    """

  private(set) var command = Command.runAll
  /// With real focus, the scale is that of the display.
  var scales: [Int] { chosenScale.map { [$0] } ?? (focus == .real ? [1] : [1, 2]) }
  private(set) var rounds = 1
  /// Whether the pictures stay when nothing fails, to look at a screen while working on it.
  private(set) var keepsPictures = false
  /// Where one scenario keeps its files.
  private(set) var folder = FileManager.default.temporaryDirectory
  var evidence: URL {
    chosenEvidence ?? URL(filePath: focus == .real ? ".build/e2e-real-focus" : ".build/e2e")
  }
  /// Which pictures become the new references, when the user asked for that.
  private(set) var approval: Approval?
  private var chosenEvidence: URL?
  private var chosenScale: Int?
  private var filter = ""
  private var focus = Scenario.Focus.quiet

  var chosen: [Scenario] {
    Scenario.all.filter {
      // Only those that show an example take pictures.
      if approval != nil { return $0.example != nil && !$0.isOnlyByName }
      return $0.focus == focus
        && (filter.isEmpty ? !$0.isOnlyByName : $0.name.localizedCaseInsensitiveContains(filter))
    }
  }

  init(_ arguments: some Sequence<String>) throws {
    var arguments = arguments.makeIterator()
    func number(_ option: String) throws -> Int {
      guard let number = arguments.next().flatMap(Int.init), number > 0 else {
        throw Failure("\(option) needs a number")
      }
      return number
    }
    func folder(_ option: String) throws -> URL {
      guard let path = arguments.next(), !path.isEmpty else {
        throw Failure("\(option) needs a folder")
      }
      return URL(filePath: path)
    }
    while let argument = arguments.next() {
      switch argument {
      case "--help": command = .help
      case "--list": command = .list
      case "--keep": keepsPictures = true
      case "--real-focus": focus = .real
      case "--another-app": command = .beAnotherApp
      case "--approve":
        guard ProcessInfo.processInfo.environment["CI"] == nil else {
          throw Failure("a person has to look at each picture, so --approve does not run in CI")
        }
        approval = Approval(names: [])
      case "--rounds": rounds = try number(argument)
      case "--scale": chosenScale = try number(argument)
      case "--evidence": chosenEvidence = try folder(argument)
      case "--folder": self.folder = try folder(argument)
      case "--scenario":
        let name = arguments.next()
        guard let scenario = Scenario.all.first(where: { $0.name == name }) else {
          throw Failure("there is no scenario “\(name ?? "")”")
        }
        command = .runOne(scenario)
      case _ where argument.hasPrefix("-"): throw Failure("unknown option \(argument)")
      default:
        if let approval {
          self.approval = Approval(names: approval.names + [argument])
        } else {
          filter = argument
        }
      }
    }
    if case .runAll = command, chosen.isEmpty { throw Failure("no scenario has that in its name") }
  }
}
