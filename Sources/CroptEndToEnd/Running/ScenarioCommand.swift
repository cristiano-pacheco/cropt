import Foundation

/// Starts this program again, for one scenario.
struct ScenarioCommand {
  let job: Runner.Job
  let temporaryFolder: URL
  let evidence: URL
  let approval: Approval?

  struct Run {
    let result: ScenarioProcess.Result
    let output: String
  }

  /// macOS itself keeps the scenario away from the user's things: whatever the code does, it cannot
  /// change a setting or write outside its own two folders and the caches of macOS.
  /// It cannot stop or control another program either.
  private static let rules = """
    (version 1)
    (allow default)
    (deny file-write*)
    (allow file-write* (subpath "/dev") (subpath "/private/var/folders"))
    (deny file-write* (subpath (param "ALL_TEMPORARY")))
    (deny user-preference-write)
    (deny appleevent-send)
    (deny signal)
    (allow signal (target self) (target children))
    (deny network*)
    (allow network* (local unix) (remote unix))
    (allow file-write* (subpath (param "EVIDENCE")) (subpath (param "TEMPORARY")))
    """

  func run() async throws -> Run {
    guard let program = Bundle.main.executableURL else {
      throw Failure("this program does not know where it is")
    }
    // Here, because the scenario may write inside this folder but not make it.
    try FileManager.default.createDirectory(at: evidence, withIntermediateDirectories: true)
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/sandbox-exec")
    process.arguments = [
      "-p", Self.rules,
      "-D", "ALL_TEMPORARY=\(path(FileManager.default.temporaryDirectory))",
      "-D", "EVIDENCE=\(path(evidence))", "-D", "TEMPORARY=\(path(temporaryFolder))",
      program.path(percentEncoded: false),
      "--scenario", job.scenario.name, "--scale", String(job.scale), "--evidence", path(evidence),
      "--folder", path(temporaryFolder),
    ]
    if let approval { process.arguments? += ["--approve"] + approval.names }
    // A file and not a pipe, because a full pipe would stop the scenario.
    let log = temporaryFolder.appending(component: "output.txt")
    try Data().write(to: log)
    let handle = try FileHandle(forWritingTo: log)
    process.standardOutput = handle
    process.standardError = handle

    let status = try await wait(for: process)
    try handle.close()
    let output = String(decoding: try Data(contentsOf: log), as: UTF8.self)
    guard process.terminationReason == .exit else {
      let reason = status == SIGKILL ? "was stopped, because it took too long" : "crashed"
      return Run(result: .failed, output: "the scenario \(reason) (signal \(status))\n\(output)")
    }
    guard let result = ScenarioProcess.Result(rawValue: status) else {
      return Run(result: .failed, output: "the scenario ended with \(status)\n\(output)")
    }
    return Run(result: result, output: output)
  }

  private func wait(for process: Process) async throws -> Int32 {
    let killer = Task {
      try await Task.sleep(for: .seconds(job.scenario.limit))
      kill(process.processIdentifier, SIGKILL)
    }
    defer { killer.cancel() }
    return try await withCheckedThrowingContinuation { continuation in
      process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
      do {
        try process.run()
      } catch {
        process.terminationHandler = nil
        continuation.resume(throwing: error)
      }
    }
  }

  /// The real path, because the rules do not follow links such as `/var`.
  private func path(_ folder: URL) -> String {
    let real = folder.resolvingSymlinksInPath().path(percentEncoded: false)
    let isPrivate = ["/var/", "/tmp/"].contains { real.hasPrefix($0) }
    let path = isPrivate ? "/private" + real : real
    return path.hasSuffix("/") ? String(path.dropLast()) : path
  }
}
