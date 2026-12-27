import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Frozen Screen")
struct FrozenScreenTests {
  private static let size = CGSize(width: 100, height: 50)
  private static let retina = Display(id: 1, size: size, scale: 2)
  private static let standard = Display(id: 2, size: size, scale: 1)
  private static let rect = CGRect(x: 10, y: 5, width: 20, height: 8)

  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt

  init() throws {
    screen = InMemoryScreen(images: try Self.images(blue: 100))
    cropt = InMemoryCropt(screen: screen)
    cropt.controller.settings[.freezesScreen] = true
  }

  /// What both displays show. `blue` tells one moment from another.
  private static func images(blue: UInt8) throws -> [Display.ID: CGImage] {
    [
      retina.id: try KnownImage.make(width: 200, height: 100, blue: blue),
      standard.id: try KnownImage.make(width: 100, height: 50, blue: blue + 1),
    ]
  }

  /// Changes what the displays show once the selection is open.
  private func changeScreenWhileSelecting() throws {
    let later = try Self.images(blue: 200)
    cropt.user.whileSelecting = { [screen] in screen.images = later }
  }

  @Test("The capture is what each display showed before the selection opened")
  func capturesTheFirstMoment() async throws {
    try changeScreenWhileSelecting()
    await cropt.capture(Self.rect, on: Self.retina)
    let onRetina = try KnownImage.rows(of: await cropt.copyNewestThumbnail())
    #expect(onRetina.count == 16)
    #expect(onRetina.first?.first == KnownImage.Pixel(red: 20, green: 10, blue: 100))

    screen.images = try Self.images(blue: 100)
    await cropt.capture(Self.rect, on: Self.standard)
    let onStandard = try KnownImage.rows(of: await cropt.copyNewestThumbnail())
    #expect(onStandard.count == 8)
    #expect(onStandard.first?.first == KnownImage.Pixel(red: 10, green: 5, blue: 101))
  }

  @Test("It is off until the user turns it on, and then the capture is what is there at the end")
  func offByDefault() async throws {
    let cropt = InMemoryCropt(screen: screen)
    let later = try Self.images(blue: 200)
    cropt.user.whileSelecting = { [screen] in screen.images = later }

    await cropt.capture(Self.rect, on: Self.retina)

    let rows = try KnownImage.rows(of: await cropt.copyNewestThumbnail())
    #expect(rows.first?.first?.blue == 200)
  }

  @Test("The selection shows the frozen image of every display")
  func coversEveryDisplay() async throws {
    var covers: [CGImage?] = []
    cropt.user.whileSelecting = { [user = cropt.user] in
      covers = [Self.retina, Self.standard].map { user.aids?.frozenImage(of: $0) }
    }

    await cropt.capture(Self.rect, on: Self.retina)

    #expect(covers.map { $0?.width } == [200, 100])
  }

  // MARK: Memory

  @Test("The frozen images leave memory when the selection ends", arguments: [true, false])
  func releasesImages(userSelects: Bool) async throws {
    weak let memory = try freezeTrackedImage()
    #expect(memory != nil)
    var wasInMemory = false
    cropt.user.whileSelecting = { [screen, weak memory] in
      screen.images = [:]
      wasInMemory = memory != nil
    }
    cropt.user.selection =
      userSelects ? AreaSelection(display: Self.retina, rect: Self.rect) : nil

    await cropt.controller.perform(.captureArea)

    #expect(wasInMemory)
    #expect(memory == nil)
    #expect(cropt.quickAccess.thumbnails.count == (userSelects ? 1 : 0))
  }

  /// Puts an image on the first display and returns its bytes, which only the image keeps alive.
  private func freezeTrackedImage() throws -> NSData {
    let bytes = NSData(data: Data(repeating: 128, count: 200 * 100 * 4))
    screen.images = [
      Self.retina.id: try KnownImage.make(width: 200, height: 100, bytes: bytes)
    ]
    return bytes
  }

  // MARK: Failures

  @Test("When the displays cannot be frozen, a message says so and no selection opens")
  func failure() async {
    screen.failure = .failed

    await cropt.capture(Self.rect, on: Self.retina)

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not capture the screen"])
    #expect(cropt.user.timesAskedToSelect == 0)
  }

  @Test("Permission taken away gives the permission message and no selection opens")
  func revokedPermission() async {
    screen.failure = .permissionDenied

    await cropt.capture(Self.rect, on: Self.retina)

    #expect(cropt.user.messages.first?.title.contains("permission") == true)
    #expect(cropt.user.timesAskedToSelect == 0)
  }

  @Test("A display that was not frozen gives a message, not an image of a later moment")
  func unknownDisplay() async throws {
    screen.images[Self.standard.id] = nil
    try changeScreenWhileSelecting()

    await cropt.capture(Self.rect, on: Self.standard)

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not capture the screen"])
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  // MARK: Other Capture Modes

  @Test("A Scrolling Capture never freezes the screen, because the user scrolls what is there now")
  func scrollingCapture() async throws {
    var cover: CGImage?
    cropt.user.whileSelecting = { [user = cropt.user] in
      cover = user.aids?.frozenImage(of: Self.standard)
    }
    screen.scrolling = [try KnownImage.make(width: 20, height: 8)]
    cropt.user.selection = AreaSelection(display: Self.standard, rect: Self.rect)
    cropt.scrollingControls.decide = { _ in .finish }

    await cropt.controller.perform(.captureScrolling)

    #expect(cover == nil)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }
}
