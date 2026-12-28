import OSLog

extension Logger {
  /// Writes to the log of macOS, where `log show` finds everything from Cropt by its subsystem.
  init(category: String) {
    self.init(subsystem: "io.github.cristiano-pacheco.cropt", category: category)
  }
}
