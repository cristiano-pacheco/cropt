/// What Cropt needs from the running macOS application.
@MainActor
public protocol ApplicationControlling: AnyObject {
  /// Ends the application.
  func quit()
}

/// Something the user can ask Cropt to do.
public enum AppCommand: Equatable, Sendable {
  /// End the application.
  case quit
}

/// One line of the menu bar menu.
public struct AppMenuItem: Equatable, Sendable {
  /// The text the user reads.
  public let title: String
  /// The letter that, with Command, triggers the item while the menu is open.
  public let keyEquivalent: String
  /// What happens when the user chooses the item.
  public let command: AppCommand
}

/// Decides what Cropt does.
///
/// The app target draws what this type describes and tells it what the user chose. Everything it
/// needs from macOS arrives through `init`, so tests can pass in-memory versions.
@MainActor
public final class AppController {
  private let application: any ApplicationControlling

  /// Creates a controller that acts on `application`.
  public init(application: any ApplicationControlling) {
    self.application = application
  }

  /// The menu bar menu, from top to bottom.
  public var menuItems: [AppMenuItem] {
    [AppMenuItem(title: "Quit Cropt", keyEquivalent: "q", command: .quit)]
  }

  /// Does what the user asked for.
  public func perform(_ command: AppCommand) {
    switch command {
    case .quit:
      application.quit()
    }
  }
}
