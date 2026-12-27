import AppKit
import Darwin

// Answers questions that only a signed, sandboxed app in a real macOS session can answer.
// scripts/probe.sh builds, signs and runs it. It is never part of Cropt.app.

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
  exit(await CaptureProbe.run())
case "hotkey":
  exit(HotKeyProbe.run(waitingFor: 30))
default:
  report("usage: CroptProbe capture|hotkey")
  exit(64)
}
