import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Self-Timer")
struct SelfTimerTests {
  private static let display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1)

  private let screen = InMemoryScreen()

  /// A Cropt whose user drags a small area.
  private func makeCropt(settings: InMemorySettings? = nil) throws -> InMemoryCropt {
    screen.images[1] = try KnownImage.make(width: 100, height: 50, blue: 1)
    let cropt = InMemoryCropt(screen: screen, settings: settings)
    cropt.user.selection = AreaSelection(
      display: Self.display, rect: CGRect(x: 0, y: 0, width: 10, height: 10))
    return cropt
  }

  /// Lets the user of `cropt` click a window that casts no shadow.
  private func offerWindow(to cropt: InMemoryCropt) throws {
    let image = try KnownImage.make(width: 20, height: 10, blue: 1)
    screen.windows[7] = InMemoryWindow(withShadow: image, withoutShadow: image)
    cropt.user.windowSelection = WindowSelection(
      window: ScreenWindow(
        id: 7, frame: CGRect(x: 0, y: 0, width: 20, height: 10), layer: 0, opacity: 1,
        isCropt: false),
      display: Self.display)
  }

  private func choose(_ title: String, in cropt: InMemoryCropt) async throws {
    let item = try #require(cropt.controller.menuGroups.joined().first { $0.title == title })
    await cropt.controller.perform(try #require(item.command))
  }

  @Test("The menu starts an Area Capture that counts down from 5 and shows the screen at the end")
  func area() async throws {
    let cropt = try makeCropt()
    let screenWithMenu = try KnownImage.make(width: 100, height: 50, blue: 2)
    cropt.clock.whileWaiting = { [screen] in
      // Nothing is captured early, and the user opens a menu in the last second.
      #expect(cropt.quickAccess.thumbnails.isEmpty)
      #expect(cropt.selfTimer.display == Self.display)
      if cropt.selfTimer.numbers.last == 1 { screen.images[1] = screenWithMenu }
    }

    try await choose("Capture Area with Self-Timer", in: cropt)

    #expect(cropt.selfTimer.numbers == [5, 4, 3, 2, 1])
    let image = try await cropt.copyNewestThumbnail()
    #expect(try KnownImage.rows(of: image).joined().allSatisfy { $0.blue == 2 })
  }

  @Test("The menu starts a Window Capture that shows the window at the end")
  func window() async throws {
    let cropt = try makeCropt()
    try offerWindow(to: cropt)
    let changed = try KnownImage.make(width: 20, height: 10, blue: 2)
    cropt.clock.whileWaiting = { [screen] in
      #expect(cropt.quickAccess.thumbnails.isEmpty)
      screen.windows[7] = InMemoryWindow(withShadow: changed, withoutShadow: changed)
    }

    try await choose("Capture Window with Self-Timer", in: cropt)

    #expect(cropt.selfTimer.numbers == [5, 4, 3, 2, 1])
    let image = try await cropt.copyNewestThumbnail()
    #expect(try KnownImage.rows(of: image).joined().allSatisfy { $0.blue == 2 })
  }

  @Test("A window moved to another display during the Self-Timer has the scale of that display")
  func windowMoved() async throws {
    let cropt = try makeCropt()
    try offerWindow(to: cropt)
    cropt.controller.settings[.scalesTo1x] = true
    let onRetina = try KnownImage.make(width: 40, height: 20)
    cropt.clock.whileWaiting = { [screen] in
      screen.windows[7] = InMemoryWindow(
        withShadow: onRetina, withoutShadow: onRetina, pixelsPerPoint: 2)
    }

    try await choose("Capture Window with Self-Timer", in: cropt)

    #expect(cropt.quickAccess.thumbnails.first?.sizeOnScreen == CGSize(width: 20, height: 10))
    #expect(try await cropt.copyNewestThumbnail().width == 20)
  }

  @Test("A display that changes its resolution during the Self-Timer decides the scale")
  func displayChanged() async throws {
    let cropt = try makeCropt()
    let sharper = try KnownImage.make(width: 200, height: 100)
    cropt.clock.whileWaiting = { [screen] in screen.images[1] = sharper }

    try await choose("Capture Area with Self-Timer", in: cropt)

    #expect(cropt.quickAccess.thumbnails.first?.sizeOnScreen == CGSize(width: 10, height: 10))
  }

  @Test("A window that closes during the Self-Timer gives a message that says so")
  func windowGone() async throws {
    let cropt = try makeCropt()
    try offerWindow(to: cropt)
    cropt.clock.whileWaiting = { [screen] in screen.windows = [:] }

    try await choose("Capture Window with Self-Timer", in: cropt)

    #expect(cropt.user.messages.map(\.title) == ["That window is no longer on screen"])
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.selfTimer.display == nil)
  }

  @Test("With Frozen Screen on, the user still chooses on the live screen and gets it as it ends")
  func frozenScreen() async throws {
    let cropt = try makeCropt()
    cropt.controller.settings[.freezesScreen] = true
    let screenWithMenu = try KnownImage.make(width: 100, height: 50, blue: 2)
    cropt.user.whileSelecting = {
      #expect(cropt.user.aids?.frozenImage(of: Self.display) == nil)
    }
    cropt.clock.whileWaiting = { [screen] in screen.images[1] = screenWithMenu }

    try await choose("Capture Area with Self-Timer", in: cropt)

    let image = try await cropt.copyNewestThumbnail()
    #expect(try KnownImage.rows(of: image).joined().allSatisfy { $0.blue == 2 })
  }

  // MARK: Interval

  @Test("The user chooses the interval, and it lasts after Cropt restarts")
  func interval() async throws {
    let settings = InMemorySettings()
    #expect(try makeCropt(settings: settings).controller.settings[.selfTimerSeconds] == 5)
    try makeCropt(settings: settings).controller.settings[.selfTimerSeconds] = 2

    let cropt = try makeCropt(settings: settings)
    let start = cropt.clock.now
    try await choose("Capture Area with Self-Timer", in: cropt)

    #expect(cropt.selfTimer.numbers == [2, 1])
    #expect(cropt.clock.now.timeIntervalSince(start) == 2)
  }

  @Test("An interval outside the limits becomes the nearest one", arguments: [(-3, 1), (999, 60)])
  func intervalOutsideLimits(chosen: Int, used: Int) async throws {
    let cropt = try makeCropt()
    cropt.controller.settings[.selfTimerSeconds] = chosen

    try await choose("Capture Area with Self-Timer", in: cropt)

    #expect(cropt.selfTimer.numbers.first == used)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: Cancelling

  @Test(
    "Cancelling at any second captures nothing, says nothing and takes it off the screen",
    arguments: [5, 3, 1])
  func cancel(at second: Int) async throws {
    let cropt = try makeCropt()
    cropt.clock.whileWaiting = {
      if cropt.selfTimer.numbers.last == second { cropt.selfTimer.userCancels() }
    }

    try await choose("Capture Area with Self-Timer", in: cropt)

    #expect(cropt.selfTimer.numbers.last == second)
    #expect(cropt.selfTimer.display == nil)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("Escape during the selection starts no Self-Timer")
  func cancelSelection() async throws {
    let cropt = try makeCropt()
    cropt.user.selection = nil

    try await choose("Capture Area with Self-Timer", in: cropt)

    #expect(cropt.selfTimer.numbers.isEmpty)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  // MARK: Another capture

  @Test(
    "Another capture asked for during a Self-Timer is ignored, and the Self-Timer goes on",
    arguments: [
      AppCommand.captureArea, .captureWindow, .captureScrolling, .captureAreaWithSelfTimer,
    ])
  func secondCapture(command: AppCommand) async throws {
    let cropt = try makeCropt()
    try offerWindow(to: cropt)
    cropt.clock.whileWaiting = { await cropt.controller.perform(command) }

    try await choose("Capture Area with Self-Timer", in: cropt)

    #expect(cropt.user.timesAskedToSelect == 1)
    #expect(cropt.selfTimer.numbers == [5, 4, 3, 2, 1])
    #expect(cropt.quickAccess.thumbnails.count == 1)

    // Afterwards, everything works again.
    cropt.clock.whileWaiting = nil
    await cropt.controller.perform(.captureArea)
    #expect(cropt.quickAccess.thumbnails.count == 2)
  }
}
