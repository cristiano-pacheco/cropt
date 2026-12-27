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
  /// Open the settings window.
  case openSettings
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
  /// What the user chose in the settings window.
  public let settings: AppSettings

  private let application: any ApplicationControlling
  private let screen: any ScreenCapturing
  private let areaSelector: any AreaSelecting
  private let clipboard: any ClipboardWriting
  private let quickAccess: any QuickAccessPresenting
  private let temporaryFiles: any TemporaryFileStoring
  private let settingsWindow: any SettingsPresenting
  private let clock: any Timekeeping
  private let messages: any MessagePresenting
  private let saver: ExportSaver
  private var isCapturing = false

  /// The Thumbnails on screen, oldest first.
  private var thumbnails: [Thumbnail] = []
  /// Where the stack is: the display of the newest Capture.
  private var quickAccessDisplay: Display?
  private var nextThumbnailNumber = 1
  /// The temporary files made for dragging.
  private var draggedFiles: [Thumbnail.ID: URL] = [:]

  private static let captureAreaShortcut = Shortcut(key: "4", modifiers: [.option, .shift])

  /// The largest preview, in pixels: sharp on a Retina display, which has 2 pixels per point.
  private static let previewLimit: CGSize = {
    let size = QuickAccessLayout().thumbnailSize
    return CGSize(width: size.width * 2, height: size.height * 2)
  }()

  /// Creates a controller that reaches macOS only through these parameters.
  public init(
    application: any ApplicationControlling,
    screen: any ScreenCapturing,
    areaSelector: any AreaSelecting,
    clipboard: any ClipboardWriting,
    quickAccess: any QuickAccessPresenting,
    temporaryFiles: any TemporaryFileStoring,
    saveFolders: any SaveFolderAccessing,
    settings: any SettingsStoring,
    settingsWindow: any SettingsPresenting,
    clock: any Timekeeping,
    messages: any MessagePresenting
  ) {
    self.application = application
    self.screen = screen
    self.areaSelector = areaSelector
    self.clipboard = clipboard
    self.quickAccess = quickAccess
    self.temporaryFiles = temporaryFiles
    self.settingsWindow = settingsWindow
    self.clock = clock
    self.messages = messages
    let settings = AppSettings(store: settings)
    self.settings = settings
    self.saver = ExportSaver(
      folders: saveFolders, settings: settings, clock: clock, messages: messages)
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
        title: "Settings…", shortcut: Shortcut(key: ",", modifiers: [.command]),
        command: .openSettings),
      AppMenuItem(
        title: "Quit Cropt", shortcut: Shortcut(key: "q", modifiers: [.command]), command: .quit),
    ]
  }

  /// The shortcuts that work while any app is in front.
  public var globalShortcuts: [GlobalShortcut] {
    [GlobalShortcut(keys: Self.captureAreaShortcut, command: .captureArea)]
  }

  /// Does what the user asked for, and returns when it is done.
  public func perform(_ command: AppCommand) async {
    switch command {
    case .captureArea:
      await captureArea()
    case .openSettings:
      settingsWindow.showSettings()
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
      try await addThumbnail(of: capture, on: selection.display)
    } catch ScreenCaptureError.permissionDenied {
      await askForPermission()
    } catch {
      _ = await messages.present(.captureFailed)
    }
  }

  // MARK: Settings

  /// Asks the user where to save captures from now on.
  public func chooseSaveFolder() async {
    _ = await saver.chooseFolder()
  }

  /// What the file would be called if the user captured and saved now.
  public var exampleFileName: String {
    saver.exampleFileName.numbered(1)
  }

  // MARK: Quick Access

  /// Does what the user asked for with one Thumbnail, and returns when it is done.
  public func perform(_ action: ThumbnailAction, on id: Thumbnail.ID) async {
    guard let thumbnail = thumbnails.first(where: { $0.id == id }) else { return }
    switch action {
    case .copy:
      await copy(thumbnail.export)
    case .save:
      guard await saver.save(thumbnail.export) else { return }
      // The user may have closed it in the meantime.
      guard let index = thumbnails.firstIndex(where: { $0.id == id }) else { return }
      thumbnails[index].isSaved = true
      showThumbnails()
    case .close:
      thumbnails.removeAll { $0.id == id }
      showThumbnails()
      if let file = draggedFiles.removeValue(forKey: id) {
        await deleteTemporaryFiles { try temporaryFiles.remove(file) }
      }
    }
  }

  private func copy(_ export: Export) async {
    guard let png = await export.dataInBackground(as: .png), clipboard.write(png: png) else {
      _ = await messages.present(.copyFailed)
      return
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
      // Encoded here and now, because macOS wants the file before the drag starts.
      guard let data = thumbnail.export.data(as: settings[.imageFormat]) else {
        throw CocoaError(.fileWriteUnknown)
      }
      let file = try temporaryFiles.write(data, named: nameForDragging(thumbnail))
      let previous = draggedFiles.updateValue(file, forKey: id)
      if let previous, previous != file {
        // The user changed how files are named since the last drag.
        do {
          try temporaryFiles.remove(previous)
        } catch {
          Task { _ = await messages.present(.temporaryFileNotDeleted) }
        }
      }
      return file
    } catch {
      // The drag cannot wait for the user to read a message.
      Task { _ = await messages.present(.dragFailed) }
      return nil
    }
  }

  /// The name of the file, with a number when another Thumbnail already has a file with that name.
  private func nameForDragging(_ thumbnail: Thumbnail) -> String {
    let others = draggedFiles.filter { $0.key != thumbnail.id }.values
    // Most Macs treat `A.png` and `a.png` as the same file.
    let taken = Set(others.map { $0.lastPathComponent.lowercased() })
    let fileName = saver.fileName(for: thumbnail.export)
    var number = 1
    while taken.contains(fileName.numbered(number).lowercased()) { number += 1 }
    return fileName.numbered(number)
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
    guard let export = await Export(of: capture.image, takenAt: clock.now),
      let preview = await preview
    else {
      throw ScreenCaptureError.failed
    }
    let id = Thumbnail.ID(number: nextThumbnailNumber)
    nextThumbnailNumber += 1
    let sizeOnScreen = CGSize(
      width: CGFloat(capture.image.width) / display.scale,
      height: CGFloat(capture.image.height) / display.scale)
    thumbnails.append(
      Thumbnail(
        id: id, preview: preview, sizeOnScreen: sizeOnScreen,
        export: export))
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
