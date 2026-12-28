import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Window Capture")
struct WindowCaptureTests {
  /// A window with rounded corners, as macOS draws it without its shadow.
  private static let plain: [[UInt8]] = [
    [0, 255, 255, 0],
    [255, 255, 255, 255],
    [0, 255, 255, 0],
  ]
  /// The same window with a soft shadow around it, on a larger clear image.
  private static let shadowed: [[UInt8]] = [
    [0, 0, 0, 0, 0, 0, 0, 0],
    [0, 40, 60, 60, 60, 40, 0, 0],
    [0, 60, 255, 255, 60, 60, 0, 0],
    [0, 60, 255, 255, 255, 60, 0, 0],
    [0, 40, 80, 80, 80, 1, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0],
  ]
  private static let selection = WindowSelection(
    window: ScreenWindow(
      id: 7, frame: CGRect(x: 10, y: 10, width: 2, height: 1.5), layer: 0, opacity: 1,
      isCropt: false),
    display: Display(id: 2, size: CGSize(width: 100, height: 50), scale: 2))

  private let screen = InMemoryScreen()
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()

  /// A Cropt whose user clicks the window above.
  private func makeCropt() throws -> InMemoryCropt {
    screen.windows[7] = InMemoryWindow(
      withShadow: try KnownImage.make(alphas: Self.shadowed),
      withoutShadow: try KnownImage.make(alphas: Self.plain), pixelsPerPoint: 2)
    let cropt = InMemoryCropt(screen: screen, temporaryFiles: disk, saveFolders: folders)
    cropt.user.windowSelection = Self.selection
    return cropt
  }

  // MARK: Starting

  @Test("The menu starts a Window Capture and gives a Thumbnail on the window's display")
  func startFromMenu() async throws {
    let cropt = try makeCropt()
    cropt.controller.settings[.includesShadow] = false

    let item = try #require(
      cropt.controller.menuGroups.joined().first { $0.title == "Capture Window" })
    await cropt.controller.perform(try #require(item.command))

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(cropt.quickAccess.display?.id == 2)
    #expect(thumbnail.sizeOnScreen == CGSize(width: 2, height: 1.5))
    #expect(try KnownImage.alphas(of: #require(thumbnail.preview)) == Self.plain)
  }

  @Test("A Window Capture works the same with Frozen Screen turned on")
  func ignoresFrozenScreen() async throws {
    let cropt = try makeCropt()
    cropt.controller.settings[.includesShadow] = false
    cropt.controller.settings[.freezesScreen] = true

    await cropt.controller.perform(.captureWindow)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.first)
    #expect(try KnownImage.alphas(of: #require(thumbnail.preview)) == Self.plain)
  }

  @Test("Option+Shift+5 starts a Window Capture")
  func startFromShortcut() async throws {
    let cropt = try makeCropt()

    await cropt.controller.start()
    let command = try #require(cropt.shortcuts.command(for: .optionShift5))
    await cropt.controller.perform(command)

    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: Shadow and transparency

  @Test("The shadow is included until the user turns it off, without empty space around it")
  func shadow() async throws {
    let cropt = try makeCropt()

    await cropt.controller.perform(.captureWindow)
    let withShadow = try await cropt.copyNewestThumbnail()

    #expect(
      try KnownImage.alphas(of: withShadow) == [
        [40, 60, 60, 60, 40],
        [60, 255, 255, 60, 60],
        [60, 255, 255, 255, 60],
        [40, 80, 80, 80, 1],
      ])

    cropt.controller.settings[.includesShadow] = false
    await cropt.controller.perform(.captureWindow)
    let withoutShadow = try await cropt.copyNewestThumbnail()

    #expect(try KnownImage.alphas(of: withoutShadow) == Self.plain)
  }

  @Test("Transparent corners survive copying, saving and dragging as PNG")
  func transparency() async throws {
    let cropt = try makeCropt()
    cropt.controller.settings[.includesShadow] = false
    await cropt.controller.perform(.captureWindow)

    let copied = try await cropt.copyNewestThumbnail()
    try await cropt.saveNewestThumbnail()
    let saved = try #require(folders.files.values.first)
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    let dragged = try #require(cropt.controller.fileForDragging(id).flatMap { disk.files[$0] })

    #expect(try KnownImage.alphas(of: copied) == Self.plain)
    #expect(try KnownImage.alphas(of: KnownImage.decode(saved)) == Self.plain)
    #expect(try KnownImage.alphas(of: KnownImage.decode(dragged)) == Self.plain)
  }

  @Test("In a JPG, the shadow lies on white and the corners are white")
  func jpg() async throws {
    // Large flat parts, because JPG blurs small details.
    let half = [UInt8](repeating: 0, count: 16) + [UInt8](repeating: 128, count: 16)
    let solid = [UInt8](repeating: 255, count: 32)
    let image = try KnownImage.make(
      alphas: Array(repeating: half, count: 16) + Array(repeating: solid, count: 16))
    let cropt = try makeCropt()
    screen.windows[7] = InMemoryWindow(withShadow: image, withoutShadow: image)
    cropt.controller.settings[.imageFormat] = .jpg
    await cropt.controller.perform(.captureWindow)

    try await cropt.saveNewestThumbnail()

    let saved = try KnownImage.decode(try #require(folders.files.values.first))
    let rows = try KnownImage.rows(of: saved)
    #expect(rows[4][4].red > 250)
    #expect((120...135).contains(rows[4][28].red), "Half black over white is grey")
    #expect(rows[28][16].red < 5)
  }

  @Test("The choice about the shadow lasts after Cropt restarts")
  func shadowSetting() {
    let settings = InMemorySettings()
    #expect(InMemoryCropt(settings: settings).controller.settings[.includesShadow])

    InMemoryCropt(settings: settings).controller.settings[.includesShadow] = false

    #expect(!InMemoryCropt(settings: settings).controller.settings[.includesShadow])
  }

  // MARK: No capture

  @Test("Escape gives no Thumbnail and leaves the clipboard as it was")
  func cancel() async throws {
    let cropt = try makeCropt()
    cropt.user.windowSelection = nil

    await cropt.controller.perform(.captureWindow)

    #expect(cropt.user.timesAskedToSelect == 1)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.clipboard.png == nil)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("A window that closes after the user chose it gives a message that says so")
  func windowGone() async throws {
    let cropt = try makeCropt()
    cropt.user.whileSelecting = { [screen] in screen.windows = [:] }

    await cropt.controller.perform(.captureWindow)

    #expect(cropt.user.messages.map(\.title) == ["That window is no longer on screen"])
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  @Test("A window that macOS draws as nothing gives a message, not an empty Thumbnail")
  func emptyWindow() async throws {
    let cropt = try makeCropt()
    let clear = try KnownImage.make(alphas: [[0, 0], [0, 0]])
    screen.windows[7] = InMemoryWindow(withShadow: clear, withoutShadow: clear)

    await cropt.controller.perform(.captureWindow)

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not capture the screen"])
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  @Test("Without permission, a message says where to grant it and nothing is chosen")
  func missingPermission() async throws {
    let cropt = try makeCropt()
    screen.hasPermission = false

    await cropt.controller.perform(.captureWindow)

    #expect(cropt.user.messages.first?.title.contains("permission") == true)
    #expect(cropt.user.timesAskedToSelect == 0)
  }
}
