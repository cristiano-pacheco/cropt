import CoreGraphics
import Foundation

/// What Cropt needs from the running macOS application.
@MainActor
public protocol ApplicationControlling: AnyObject {
  /// Ends the application.
  func quit()
}

/// Something the user can ask Cropt to do.
public enum AppCommand: Equatable, Sendable {
  /// Let the user drag a rectangle and show a Thumbnail of that part of the screen.
  case captureArea
  /// Let the user drag a rectangle and scroll what is under it, and show a Thumbnail of all of it.
  case captureScrolling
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
  private let scrollingControls: any ScrollingControlsPresenting
  private let clipboard: any ClipboardWriting
  private let quickAccess: any QuickAccessPresenting
  private let temporaryFiles: any TemporaryFileStoring
  private let messages: any MessagePresenting
  private let tallestScrollingCapture: Int
  private var isCapturing = false

  /// The Thumbnails on screen, oldest first.
  private var thumbnails: [Thumbnail] = []
  /// Where the stack is: the display of the newest Capture.
  private var quickAccessDisplay: Display?
  private var nextThumbnailNumber = 1
  /// The temporary files made for dragging.
  private var draggedFiles: [Thumbnail.ID: URL] = [:]

  private static let captureAreaShortcut = Shortcut(key: "4", modifiers: [.option, .shift])
  private static let captureScrollingShortcut = Shortcut(key: "6", modifiers: [.option, .shift])

  /// The largest preview, in pixels: sharp on a Retina display, which has 2 pixels per point.
  private static let previewLimit: CGSize = {
    let size = QuickAccessLayout().thumbnailSize
    return CGSize(width: size.width * 2, height: size.height * 2)
  }()

  /// Creates a controller that reaches macOS only through these parameters.
  ///
  /// `tallestScrollingCapture` is in pixels. JPEG files cannot be taller than 65,535 pixels.
  public init(
    application: any ApplicationControlling,
    screen: any ScreenCapturing,
    areaSelector: any AreaSelecting,
    scrollingControls: any ScrollingControlsPresenting,
    clipboard: any ClipboardWriting,
    quickAccess: any QuickAccessPresenting,
    temporaryFiles: any TemporaryFileStoring,
    messages: any MessagePresenting,
    tallestScrollingCapture: Int = 60_000
  ) {
    self.application = application
    self.screen = screen
    self.areaSelector = areaSelector
    self.scrollingControls = scrollingControls
    self.clipboard = clipboard
    self.quickAccess = quickAccess
    self.temporaryFiles = temporaryFiles
    self.messages = messages
    self.tallestScrollingCapture = tallestScrollingCapture
  }

  /// Gets Cropt ready. Call it once, when the application opens.
  ///
  /// Deletes the temporary files that a forced quit left behind.
  public func start() async {
    await deleteTemporaryFiles { try temporaryFiles.removeAll() }
  }

  /// Cleans up. Call it when the application is about to quit.
  public func stop() {
    // There is no time left to tell the user about a failure. `start` tries again next time.
    try? temporaryFiles.removeAll()
  }

  /// The menu bar menu, from top to bottom.
  public var menuItems: [AppMenuItem] {
    [
      AppMenuItem(title: "Capture Area", shortcut: Self.captureAreaShortcut, command: .captureArea),
      AppMenuItem(
        title: "Capture Scrolling Content", shortcut: Self.captureScrollingShortcut,
        command: .captureScrolling),
      AppMenuItem(
        title: "Quit Cropt", shortcut: Shortcut(key: "q", modifiers: [.command]), command: .quit),
    ]
  }

  /// The shortcuts that work while any app is in front.
  public var globalShortcuts: [GlobalShortcut] {
    [
      GlobalShortcut(keys: Self.captureAreaShortcut, command: .captureArea),
      GlobalShortcut(keys: Self.captureScrollingShortcut, command: .captureScrolling),
    ]
  }

  /// Does what the user asked for, and returns when it is done.
  public func perform(_ command: AppCommand) async {
    switch command {
    case .captureArea:
      await captureArea()
    case .captureScrolling:
      await captureScrolling()
    case .quit:
      application.quit()
    }
  }

  private func captureArea() async {
    await capture { selection in
      let displayImage = try await screen.image(of: selection.display)
      guard let capture = Capture(of: selection, in: displayImage) else {
        throw ScreenCaptureError.failed
      }
      return capture
    }
  }

  private func captureScrolling() async {
    let session = ScrollingSession(
      screen: screen, controls: scrollingControls, tallestImage: tallestScrollingCapture)
    // Closes only after the Thumbnail is there, because a tall image takes a moment.
    await capture(
      { try await session.capture($0) }, whenDone: { scrollingControls.close() })
  }

  /// Lets the user choose an area and shows a Thumbnail of the Capture that `take` makes of it.
  /// `take` returns `nil` when the user cancels.
  /// `whenDone` runs once the Thumbnail is there or nothing was captured, before any message.
  private func capture(
    _ take: (AreaSelection) async throws -> Capture?, whenDone: () -> Void = {}
  ) async {
    // One at a time: a second shortcut press must not open another selection.
    guard !isCapturing else { return }
    isCapturing = true
    defer { isCapturing = false }

    guard screen.hasPermission else { return await askForPermission() }
    guard let selection = await areaSelector.selectArea() else { return }
    do {
      defer { whenDone() }
      guard let capture = try await take(selection) else { return }
      try await addThumbnail(of: capture, on: selection.display)
    } catch ScreenCaptureError.permissionDenied {
      await askForPermission()
    } catch {
      _ = await messages.present(.captureFailed)
    }
  }

  // MARK: Quick Access

  /// The buttons of every Thumbnail, in reading order.
  public var thumbnailButtons: [ThumbnailButton] {
    [
      ThumbnailButton(title: "Copy", action: .copy),
      ThumbnailButton(title: "Close", action: .close),
    ]
  }

  /// Does what the user asked for with one Thumbnail, and returns when it is done.
  public func perform(_ action: ThumbnailAction, on id: Thumbnail.ID) async {
    guard let thumbnail = thumbnails.first(where: { $0.id == id }) else { return }
    switch action {
    case .copy:
      if !clipboard.write(png: thumbnail.png) {
        _ = await messages.present(.copyFailed)
      }
    case .close:
      thumbnails.removeAll { $0.id == id }
      showThumbnails()
      if let file = draggedFiles.removeValue(forKey: id) {
        await deleteTemporaryFiles { try temporaryFiles.remove(file) }
      }
    }
  }

  /// Writes the whole image to a temporary file that the user can drag into another app.
  ///
  /// The file exists until the Thumbnail closes. Returns `nil`, and tells the user, when it could
  /// not be written.
  public func fileForDragging(_ id: Thumbnail.ID) -> URL? {
    guard let thumbnail = thumbnails.first(where: { $0.id == id }) else { return nil }
    do {
      // Written again for every drag, because macOS may clear old temporary files by itself.
      let file = try temporaryFiles.write(thumbnail.png, named: "Capture \(id.number).png")
      draggedFiles[id] = file
      return file
    } catch {
      // The drag cannot wait for the user to read a message.
      Task { _ = await messages.present(.dragFailed) }
      return nil
    }
  }

  private func deleteTemporaryFiles(_ delete: () throws -> Void) async {
    do {
      try delete()
    } catch {
      _ = await messages.present(.temporaryFileNotDeleted)
    }
  }

  private func addThumbnail(of capture: Capture, on display: Display) async throws {
    async let preview = capture.preview(fitting: Self.previewLimit)
    guard let png = await capture.pngData(), let preview = await preview else {
      throw ScreenCaptureError.failed
    }
    let id = Thumbnail.ID(number: nextThumbnailNumber)
    nextThumbnailNumber += 1
    let sizeOnScreen = CGSize(
      width: CGFloat(capture.image.width) / display.scale,
      height: CGFloat(capture.image.height) / display.scale)
    thumbnails.append(
      Thumbnail(id: id, preview: preview, sizeOnScreen: sizeOnScreen, png: png))
    quickAccessDisplay = display
    showThumbnails()
  }

  private func showThumbnails() {
    guard let quickAccessDisplay else { return }
    quickAccess.show(thumbnails, on: quickAccessDisplay)
  }

  private func askForPermission() async {
    if await messages.present(.permissionNeeded) {
      screen.openPermissionSettings()
    }
  }
}
