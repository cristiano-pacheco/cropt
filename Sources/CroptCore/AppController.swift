/// What Cropt needs from the running macOS application.
@MainActor
public protocol ApplicationControlling: AnyObject {
  /// Ends the application.
  func quit()
}

/// Something the user can ask Cropt to do.
public enum AppCommand: Equatable, Sendable {
  /// Let the user drag a rectangle and copy that part of the screen.
  case captureArea
  /// End the application.
  case quit
}

/// One line of the menu bar menu.
public struct AppMenuItem: Equatable, Sendable {
  /// The text the user reads.
  public let title: String
  /// The keys shown beside the title. They also choose the item while the menu is open.
  public let shortcut: Shortcut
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
  private let screen: any ScreenCapturing
  private let areaSelector: any AreaSelecting
  private let clipboard: any ClipboardWriting
  private let messages: any MessagePresenting
  private var isCapturing = false

  private static let captureAreaShortcut = Shortcut(key: "4", modifiers: [.option, .shift])

  /// Creates a controller that reaches macOS only through these parameters.
  public init(
    application: any ApplicationControlling,
    screen: any ScreenCapturing,
    areaSelector: any AreaSelecting,
    clipboard: any ClipboardWriting,
    messages: any MessagePresenting
  ) {
    self.application = application
    self.screen = screen
    self.areaSelector = areaSelector
    self.clipboard = clipboard
    self.messages = messages
  }

  /// The menu bar menu, from top to bottom.
  public var menuItems: [AppMenuItem] {
    [
      AppMenuItem(title: "Capture Area", shortcut: Self.captureAreaShortcut, command: .captureArea),
      AppMenuItem(
        title: "Quit Cropt", shortcut: Shortcut(key: "q", modifiers: [.command]), command: .quit),
    ]
  }

  /// The shortcuts that work while any app is in front.
  public var globalShortcuts: [GlobalShortcut] {
    [GlobalShortcut(shortcut: Self.captureAreaShortcut, command: .captureArea)]
  }

  /// Does what the user asked for, and returns when it is done.
  public func perform(_ command: AppCommand) async {
    switch command {
    case .captureArea:
      await captureArea()
    case .quit:
      application.quit()
    }
  }

  private func captureArea() async {
    // One at a time: a second shortcut press must not open another selection.
    guard !isCapturing else { return }
    isCapturing = true
    defer { isCapturing = false }

    guard screen.hasPermission else { return await askForPermission() }
    guard let selection = await areaSelector.selectArea() else { return }
    do {
      let displayImage = try await screen.image(of: selection.display)
      guard let capture = Capture(of: selection, in: displayImage) else {
        throw ScreenCaptureError.failed
      }
      await copy(capture)
    } catch ScreenCaptureError.permissionDenied {
      await askForPermission()
    } catch {
      _ = await messages.present(.captureFailed)
    }
  }

  private func copy(_ capture: Capture) async {
    guard let png = await capture.pngData(), clipboard.write(png: png) else {
      _ = await messages.present(.copyFailed)
      return
    }
  }

  private func askForPermission() async {
    if await messages.present(.permissionNeeded) {
      screen.openPermissionSettings()
    }
  }
}
