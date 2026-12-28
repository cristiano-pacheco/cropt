import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("Crosshair and magnifier")
struct SelectionAidsTests {
  private static let retina = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 2)

  private let screen: InMemoryScreen
  private let cropt: InMemoryCropt

  init() throws {
    screen = InMemoryScreen(images: [
      Self.retina.id: try KnownImage.make(width: 200, height: 100, blue: 100)
    ])
    cropt = InMemoryCropt(screen: screen)
  }

  // MARK: Settings

  @Test("Every option is off until the user turns it on, and stays on after Cropt restarts")
  func persists() {
    let disk = InMemorySettings()
    let options: [SettingKey<Bool>] = [.showsCrosshair, .showsMagnifier, .freezesScreen]
    let first = InMemoryCropt(settings: disk).controller.settings
    #expect(options.map { first[$0] } == [false, false, false])

    for option in options { first[option] = true }

    let second = InMemoryCropt(settings: disk).controller.settings
    #expect(options.map { second[$0] } == [true, true, true])
  }

  @Test(
    "The selection shows what the user turned on",
    arguments: [AppCommand.captureArea, .captureScrolling], [true, false])
  func followsSettings(command: AppCommand, isOn: Bool) async {
    cropt.controller.settings[.showsCrosshair] = isOn
    cropt.controller.settings[.showsMagnifier] = !isOn
    var shown: [Bool?] = []
    cropt.user.whileSelecting = { [user = cropt.user] in
      shown = [user.aids?.showsCrosshair, user.aids?.showsMagnifier]
    }

    await cropt.controller.perform(command)

    #expect(shown == [isOn, !isOn])
  }

  @Test("The first three selections say how to select, also after Cropt restarts")
  func hint() async {
    let disk = InMemorySettings()
    var hints: [Bool] = []
    for command in [AppCommand.captureArea, .captureScrolling, .captureArea, .captureArea] {
      let cropt = InMemoryCropt(screen: screen, settings: disk)
      cropt.user.whileSelecting = { [user = cropt.user] in hints.append(user.aids?.hint != nil) }
      await cropt.controller.perform(command)
    }
    #expect(hints == [true, true, true, false])
  }

  // MARK: What the magnifier shows

  /// The colour the magnifier gets for the first pixel, after the screen changed.
  private func magnifiedBlue(freezing: Bool) async throws -> UInt8? {
    cropt.controller.settings[.showsMagnifier] = true
    cropt.controller.settings[.freezesScreen] = freezing
    let later = try KnownImage.make(width: 200, height: 100, blue: 200)
    var image: CGImage?
    cropt.user.whileSelecting = { [screen, user = cropt.user] in
      screen.images[Self.retina.id] = later
      guard let images = user.aids?.magnifierImages(of: Self.retina) else { return }
      var iterator = images.makeAsyncIterator()
      image = try? await iterator.next()
    }
    await cropt.controller.perform(.captureArea)
    return try KnownImage.rows(of: try #require(image)).first?.first?.blue
  }

  @Test("The magnifier follows what the display shows now")
  func magnifiesLive() async throws {
    #expect(try await magnifiedBlue(freezing: false) == 200)
  }

  @Test("With Frozen Screen, the magnifier shows the frozen image")
  func magnifiesFrozen() async throws {
    #expect(try await magnifiedBlue(freezing: true) == 100)
  }

  @Test("The centre of the magnifier is the corner where the capture starts", arguments: [1, 2])
  func matchesCapture(scale: Int) async throws {
    let display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: CGFloat(scale))
    let displayImage = try KnownImage.make(width: 100 * scale, height: 50 * scale)
    screen.images[display.id] = displayImage
    let pointer = CGPoint(x: 30.3, y: 20.6)
    var drag = AreaDrag(on: display, from: pointer)
    drag.move(to: CGPoint(x: 60, y: 40))
    cropt.user.selection = drag.selection
    await cropt.controller.perform(.captureArea)
    let capture = try KnownImage.rows(of: await cropt.copyNewestThumbnail())

    let magnified = try #require(
      Magnifier(on: display).image(
        around: display.pixelCorner(closestTo: pointer), in: displayImage))
    let rows = try KnownImage.rows(of: magnified)

    // 16 pixels each way, so the corner is where the first 8 end.
    #expect(rows.count == 16 && rows.allSatisfy { $0.count == 16 })
    #expect(rows[8][8] == capture.first?.first)
    #expect(rows[15][15] == capture[7][7])
  }

  @Test("Every pixel of the magnifier is one pixel of a Retina display")
  func realPixels() throws {
    let image = try KnownImage.make(width: 200, height: 100, blue: 7)

    let magnified = Magnifier(on: Self.retina).image(
      around: CGPoint(x: 50.5, y: 20), in: image)

    let rows = try KnownImage.rows(of: try #require(magnified))
    let expected = (32..<48).map { row in
      (93..<109).map { KnownImage.Pixel(red: $0, green: row, blue: 7) }
    }
    #expect(rows == expected)
  }

  @Test("Past the edge of the display, the magnifier is grey")
  func edges() throws {
    let image = try KnownImage.make(width: 200, height: 100, blue: 7)
    let magnifier = Magnifier(on: Self.retina)
    let grey = KnownImage.Pixel(red: 217, green: 217, blue: 217)

    let topLeft = try KnownImage.rows(
      of: try #require(magnifier.image(around: .zero, in: image)))
    #expect(topLeft[8][8] == KnownImage.Pixel(red: 0, green: 0, blue: 7))
    #expect(topLeft[7][8] == grey)
    #expect(topLeft[8][7] == grey)

    let bottomRight = try KnownImage.rows(
      of: try #require(magnifier.image(around: CGPoint(x: 100, y: 50), in: image)))
    #expect(bottomRight[7][7] == KnownImage.Pixel(red: 199, green: 99, blue: 7))
    #expect(bottomRight[8][7] == grey)
    #expect(bottomRight[7][8] == grey)
  }

  // MARK: Where the magnifier is

  @Test(
    "The magnifier stays on the display and never covers the pointer",
    arguments: [
      CGPoint.zero, CGPoint(x: 1920, y: 0), CGPoint(x: 0, y: 1080), CGPoint(x: 1920, y: 1080),
      CGPoint(x: 960, y: 540),
    ])
  func position(pointer: CGPoint) {
    let display = Display(id: 1, size: CGSize(width: 1920, height: 1080), scale: 1)

    let frame = Magnifier(on: display).frame(at: pointer, selecting: nil)

    #expect(CGRect(origin: .zero, size: display.size).contains(frame))
    #expect(!frame.insetBy(dx: -8, dy: -8).contains(pointer))
  }

  @Test("During a drag, the magnifier is outside the area")
  func leavesAreaVisible() {
    let display = Display(id: 1, size: CGSize(width: 1920, height: 1080), scale: 1)
    let area = CGRect(x: 800, y: 400, width: 200, height: 200)
    let magnifier = Magnifier(on: display)

    for x in [area.minX, area.maxX] {
      for y in [area.minY, area.maxY] {
        let frame = magnifier.frame(at: CGPoint(x: x, y: y), selecting: area)
        #expect(!frame.intersects(area))
      }
    }
  }
}
