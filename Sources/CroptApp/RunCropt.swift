import AppKit

/// Runs Cropt until the user quits.
///
/// The app is a library, because the end-to-end tests cannot import an executable.
@MainActor
public func runCropt() {
  let application = NSApplication.shared
  let delegate = AppDelegate(application: application, system: .real(for: application))
  application.delegate = delegate
  // The application does not keep its delegate alive by itself.
  withExtendedLifetime(delegate) { application.run() }
}
