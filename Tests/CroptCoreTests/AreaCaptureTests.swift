import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Area Capture")
struct AreaCaptureTests {
  private let user = ScriptedUser()
  private let clipboard = InMemoryClipboard()

  private func makeController(screen: InMemoryScreen, clipboard: InMemoryClipboard? = nil)
    -> AppController
  {
    AppController(
      application: InMemoryApplication(), screen: screen, areaSelector: user,
      clipboard: clipboard ?? self.clipboard, messages: user)
  }

  @Test("The selected area of a Retina display reaches the clipboard pixel for pixel")
  func captureOnRetinaDisplay() async throws {
    let display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 2)
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 200, height: 100)])
    user.selection = AreaSelection(
      display: display, rect: CGRect(x: 10, y: 5, width: 20.5, height: 8))

    await makeController(screen: screen).perform(.captureArea)

    let image = try KnownImage.decode(png: try #require(clipboard.png))
    #expect(image.width == 41)
    #expect(image.height == 16)
    let rows = try KnownImage.rows(of: image)
    #expect(rows.first?.first == KnownImage.Pixel(red: 20, green: 10, blue: 0))
    #expect(rows.last?.last == KnownImage.Pixel(red: 60, green: 25, blue: 0))
  }

  @Test("The capture comes from the display the user selected on, at that display's scale")
  func captureOnEachDisplay() async throws {
    let screen = InMemoryScreen(images: [
      1: try KnownImage.make(width: 200, height: 100, blue: 100),
      2: try KnownImage.make(width: 100, height: 50, blue: 200),
    ])
    let controller = makeController(screen: screen)
    let size = CGSize(width: 100, height: 50)
    let rect = CGRect(x: 10, y: 5, width: 20, height: 8)

    user.selection = AreaSelection(display: Display(id: 1, size: size, scale: 2), rect: rect)
    await controller.perform(.captureArea)
    let retina = try KnownImage.rows(
      of: KnownImage.decode(png: try #require(clipboard.png)))

    user.selection = AreaSelection(display: Display(id: 2, size: size, scale: 1), rect: rect)
    await controller.perform(.captureArea)
    let standard = try KnownImage.rows(
      of: KnownImage.decode(png: try #require(clipboard.png)))

    #expect(retina.count == 16)
    #expect(retina.first?.count == 40)
    #expect(retina.first?.first == KnownImage.Pixel(red: 20, green: 10, blue: 100))
    #expect(standard.count == 8)
    #expect(standard.first?.count == 20)
    #expect(standard.first?.first == KnownImage.Pixel(red: 10, green: 5, blue: 200))
  }

  @Test("The clipboard gets nothing from outside the selected area")
  func leavesOutUnselectedPixels() async throws {
    let display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1)
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    user.selection = AreaSelection(
      display: display, rect: CGRect(x: 30, y: 20, width: 10, height: 10))

    await makeController(screen: screen).perform(.captureArea)

    let image = try KnownImage.decode(png: try #require(clipboard.png))
    let pixels = try KnownImage.rows(of: image).joined()
    #expect(pixels.allSatisfy { (30..<40).contains($0.red) && (20..<30).contains($0.green) })
  }

  @Test("Escape leaves the clipboard as it was")
  func cancel() async {
    let before = Data("copied earlier".utf8)
    let clipboard = InMemoryClipboard(png: before)
    user.selection = nil

    await makeController(screen: InMemoryScreen(), clipboard: clipboard).perform(.captureArea)

    #expect(user.timesAskedToSelect == 1)
    #expect(clipboard.png == before)
    #expect(user.messages.isEmpty)
  }

  @Test("Asking for a capture during another one does not start a second selection")
  func ignoresSecondRequest() async throws {
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    let controller = makeController(screen: screen)
    user.selection = Self.smallSelection
    user.whileSelecting = { [weak user] in
      user?.whileSelecting = nil
      await controller.perform(.captureArea)
    }

    await controller.perform(.captureArea)
    #expect(user.timesAskedToSelect == 1)

    await controller.perform(.captureArea)
    #expect(user.timesAskedToSelect == 2)
  }

  // MARK: Starting

  @Test("The menu starts an Area Capture")
  func startFromMenu() async throws {
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    let controller = makeController(screen: screen)
    user.selection = Self.smallSelection

    let item = try #require(controller.menuItems.first { $0.title == "Capture Area" })
    await controller.perform(item.command)

    #expect(clipboard.png != nil)
  }

  @Test("Option+Shift+4 starts an Area Capture")
  func startFromShortcut() async throws {
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    let controller = makeController(screen: screen)
    user.selection = Self.smallSelection

    let shortcut = try #require(
      controller.globalShortcuts.first {
        $0.shortcut.key == "4" && $0.shortcut.modifiers == [.option, .shift]
      })
    await controller.perform(shortcut.command)

    #expect(clipboard.png != nil)
  }

  // MARK: Permission and failures

  @Test("Without permission, a message says where to grant it and opens System Settings")
  func missingPermission() async throws {
    let screen = InMemoryScreen()
    screen.hasPermission = false
    user.acceptsMessages = true

    await makeController(screen: screen).perform(.captureArea)

    let message = try #require(user.messages.first)
    #expect(message.title.contains("permission"))
    #expect(
      message.text.contains(
        "System Settings > Privacy & Security > Screen & System Audio Recording"))
    #expect(screen.isPermissionSettingsOpen)
    #expect(user.timesAskedToSelect == 0)
    #expect(clipboard.png == nil)
  }

  @Test("The user can close the permission message without opening System Settings")
  func declinePermission() async {
    let screen = InMemoryScreen()
    screen.hasPermission = false

    await makeController(screen: screen).perform(.captureArea)

    #expect(user.messages.count == 1)
    #expect(!screen.isPermissionSettingsOpen)
  }

  @Test("Permission taken away while Cropt runs gives the same message")
  func revokedPermission() async {
    let screen = InMemoryScreen()
    screen.failure = .permissionDenied
    user.selection = Self.smallSelection
    user.acceptsMessages = true

    await makeController(screen: screen).perform(.captureArea)

    #expect(user.messages.count == 1)
    #expect(user.messages.first?.title.contains("permission") == true)
    #expect(screen.isPermissionSettingsOpen)
    #expect(clipboard.png == nil)
  }

  @Test("A failed capture tells the user and leaves the clipboard as it was")
  func failedCapture() async {
    let before = Data("copied earlier".utf8)
    let clipboard = InMemoryClipboard(png: before)
    let screen = InMemoryScreen()
    screen.failure = .failed
    user.selection = Self.smallSelection

    await makeController(screen: screen, clipboard: clipboard).perform(.captureArea)

    #expect(user.messages.map(\.title) == ["Cropt could not capture the screen"])
    #expect(clipboard.png == before)
  }

  @Test("The user is told when the clipboard refuses the image")
  func failedCopy() async throws {
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    clipboard.refusesWrites = true
    user.selection = Self.smallSelection

    await makeController(screen: screen).perform(.captureArea)

    #expect(user.messages.map(\.title) == ["Cropt could not copy the capture"])
  }

  private static let smallSelection = AreaSelection(
    display: Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1),
    rect: CGRect(x: 0, y: 0, width: 10, height: 10))
}
