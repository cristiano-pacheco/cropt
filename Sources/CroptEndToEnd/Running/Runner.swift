import Foundation

/// Runs scenarios, each in its own process and several at once, and says how it went.
struct Runner {
  /// How long one scenario may take, in seconds.
  static let limit: TimeInterval = 20

  struct Job: Sendable {
    let scenario: Scenario
    let scale: Int
    var title: String { "\(scenario.name) (\(scale)x)" }
  }

  struct Outcome: Sendable {
    let job: Job
    let result: ScenarioProcess.Result
    let output: String
    let seconds: TimeInterval
  }

  /// How often to run everything.
  var rounds = 1
  /// Whether the pictures of a scenario stay when it does not fail.
  var keepsPictures = false
  /// Which references the scenarios replace.
  var approval: Approval?
  let evidence: URL
  let jobs: [Job]

  init(_ scenarios: [Scenario], scales: [Int], evidence: URL) {
    self.evidence = evidence
    jobs = scenarios.flatMap { scenario in scales.map { Job(scenario: scenario, scale: $0) } }
  }

  /// Returns whether everything went as it should.
  func run() async -> Bool {
    let start = ContinuousClock.now
    try? FileManager.default.removeItem(at: evidence)
    var failed: [Outcome] = []
    var slowest: Outcome?
    var known: Set<String> = []
    for round in 1...rounds {
      let outcomes = await runOnce(round)
      for outcome in outcomes {
        if outcome.result == .failed { failed.append(outcome) }
        if outcome.result == .passedWithKnownFailure {
          known.formUnion(
            outcome.output.split(separator: "\n").filter { $0.contains("(ticket ") }.map(
              String.init))
        }
        if outcome.seconds > slowest?.seconds ?? 0 { slowest = outcome }
      }
      if rounds > 1 {
        let failures = outcomes.count { $0.result == .failed }
        print(
          "round \(round) of \(rounds): \(outcomes.count - failures) passed, \(failures) failed")
      }
    }

    for line in known.sorted() { print("KNOWN FAILURE  \(line)") }
    let took = (ContinuousClock.now - start).components.seconds
    print(
      "\(jobs.count * rounds - failed.count) of \(jobs.count * rounds) runs passed in \(took) s")
    if let slowest {
      print("The slowest took \(slowest.seconds.rounded(toPlaces: 1)) s: \(slowest.job.title)")
    }
    for title in Set(failed.map(\.job.title)).sorted() { print("FAILED  \(title)") }
    return failed.isEmpty && !jobs.isEmpty
  }

  private func runOnce(_ round: Int) async -> [Outcome] {
    // Quiet scenarios do not notice each other. Those that take the focus run alone, at the end.
    let quiet = jobs.filter { $0.scenario.focus == .quiet }
    var outcomes = await withTaskGroup(of: Outcome.self) { group in
      var waiting = quiet[...]
      var outcomes: [Outcome] = []
      for _ in 0..<ProcessInfo.processInfo.activeProcessorCount {
        if let job = waiting.popFirst() { group.addTask { await start(job, round: round) } }
      }
      while let outcome = await group.next() {
        report(outcome)
        outcomes.append(outcome)
        if let job = waiting.popFirst() { group.addTask { await start(job, round: round) } }
      }
      return outcomes
    }
    for job in jobs where job.scenario.focus == .real {
      let outcome = await start(job, round: round)
      report(outcome)
      outcomes.append(outcome)
    }
    return outcomes
  }

  private func report(_ outcome: Outcome) {
    guard rounds == 1 || outcome.result == .failed else { return }
    let word = outcome.result == .failed ? "FAILED" : "ok    "
    print("\(word)  \(outcome.job.title)  \(outcome.seconds.rounded(toPlaces: 1)) s")
    if outcome.result == .failed {
      print(outcome.output.split(separator: "\n").map { "        \($0)" }.joined(separator: "\n"))
    }
  }

  // MARK: Processes

  private func start(_ job: Job, round: Int) async -> Outcome {
    let start = ContinuousClock.now
    var result = ScenarioProcess.Result.failed
    var output = ""
    let evidence = evidence(of: job, round: round)
    do {
      let folder = try makeTemporaryFolder()
      defer { try? FileManager.default.removeItem(at: folder) }
      let run = try await ScenarioCommand(
        job: job, temporaryFolder: folder,
        evidence: evidence, approval: approval
      ).run()
      output = run.output
      if approval != nil { try adoptPictures(from: evidence) }
      if run.result != .failed, !keepsPictures { try FileManager.default.removeItem(at: evidence) }
      result = run.result
    } catch {
      output = "could not start the scenario: \(error)"
    }
    let time = (ContinuousClock.now - start).components
    return Outcome(
      job: job, result: result, output: output,
      seconds: TimeInterval(time.seconds) + TimeInterval(time.attoseconds) / 1e18)
  }

  /// Makes the pictures that a scenario approved the new references.
  private func adoptPictures(from evidence: URL) throws {
    let folder = evidence.appending(component: References.approvedFolder)
    // It is not there when every picture was as before.
    guard let names = try? FileManager.default.subpathsOfDirectory(atPath: folder.path()) else {
      return
    }
    for name in names.sorted() where name.hasSuffix(".png") {
      let target = References.folder.appending(path: name)
      try FileManager.default.createDirectory(
        at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(contentsOf: folder.appending(path: name)).write(to: target)
      print("approved  \(target.relativePath)")
    }
  }

  private func evidence(of job: Job, round: Int) -> URL {
    // Later rounds must not delete what an earlier one left.
    let suffix = rounds == 1 ? "" : "-round-\(round)"
    return evidence.appending(component: "\(job.scenario.folderName)-\(job.scale)x\(suffix)")
  }

  private func makeTemporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory
      .appending(component: "cropt-e2e-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    return folder
  }
}

extension TimeInterval {
  fileprivate func rounded(toPlaces places: Int) -> String {
    formatted(.number.precision(.fractionLength(places)).locale(Locale(identifier: "en_US")))
  }
}
