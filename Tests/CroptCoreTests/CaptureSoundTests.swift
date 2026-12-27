import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("The capture sound")
struct CaptureSoundTests {
  private let screen: InMemoryScreen
  private let store = InMemorySettings()

  init() throws {
    screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
  }

  @Test("Every Capture makes a sound")
  func playsByDefault() async {
    let cropt = InMemoryCropt(screen: screen)

    await cropt.capture()
    await cropt.capture()

    #expect(cropt.sounds.timesPlayed == 2)
  }

  @Test("Without a Capture there is no sound")
  func nothingCaptured() async {
    let cropt = InMemoryCropt(screen: screen)

    await cropt.controller.perform(.captureArea)  // The user presses Escape.
    screen.failure = .failed
    await cropt.capture()

    #expect(cropt.sounds.timesPlayed == 0)
  }

  @Test("Turned off, Cropt stays silent, also after a restart")
  func turnedOff() async {
    let before = InMemoryCropt(screen: screen, settings: store)
    before.controller.settings[.playsSounds] = false
    await before.capture()

    let after = InMemoryCropt(screen: screen, settings: store)
    await after.capture()

    #expect(before.sounds.timesPlayed + after.sounds.timesPlayed == 0)
    #expect(after.quickAccess.thumbnails.count == 1)
  }
}
