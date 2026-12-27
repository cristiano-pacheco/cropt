import AppKit
import Darwin

// Answers questions that only a signed, sandboxed app in a real macOS session can answer.
// scripts/probe.sh builds, signs and runs it. It is never part of Cropt.app.

/// How a check ended. The raw value is the exit code.
enum ProbeResult: Int32 {
  case passed = 0
  case failed = 1
  /// The check could not run, so it says nothing either way.
  case notObserved = 2
}

/// Prints one line of evidence straight away, even when the output goes to a file.
func report(_ line: String) {
  print(line)
  fflush(nil)
}

let mode = CommandLine.arguments.dropFirst().first ?? ""
report("mode: \(mode)")
report("sandbox: \(ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] ?? "OFF")")

switch mode {
case "capture":
  exit(await CaptureProbe.run().rawValue)
case "freeze":
  exit(await FreezeProbe.run().rawValue)
case "hotkey":
  exit(HotKeyProbe.run(waitingFor: 30).rawValue)
default:
  report("usage: CroptProbe capture|freeze|hotkey")
  exit(64)
}
