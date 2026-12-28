import Foundation

// scripts/e2e.sh runs this. It is never part of the app.

unsafe setvbuf(stdout, nil, _IOLBF, 0)
let options: Options
do {
  options = try Options(CommandLine.arguments.dropFirst())
} catch {
  print("\((error as? Failure)?.message ?? "\(error)")\n\n\(Options.help)")
  exit(64)
}

switch options.command {
case .help:
  print(Options.help)
case .list:
  for scenario in options.chosen { print(scenario.name) }
case .runOne(let scenario):
  ScenarioProcess.run(
    scenario, scale: CGFloat(options.scales.first ?? 2), folder: options.folder,
    evidence: options.evidence, approval: options.approval)
case .beAnotherApp:
  AnotherApp.run()
case .runAll:
  var runner = Runner(options.chosen, scales: options.scales, evidence: options.evidence)
  runner.keepsPictures = options.keepsPictures
  runner.rounds = options.rounds
  runner.approval = options.approval
  let ready = runner
  // Not `await` here: the main thread would be busy with it, and then a scenario could not use it.
  Task { exit(await ready.run() ? 0 : 1) }
  dispatchMain()
}
