import CoreGraphics
import CroptCore
import Testing

@MainActor
@Suite("Quick Access settings")
struct QuickAccessSettingsTests {
  private let store = InMemorySettings()
  private let screen: InMemoryScreen

  init() throws {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let image = try KnownImage.make(width: 1000, height: 200, filledWith: white, in: space)
    screen = InMemoryScreen(images: [1: image])
  }

  @Test("Thumbnails start in the bottom left corner, medium sized")
  func defaults() async {
    let cropt = InMemoryCropt(screen: screen)

    await cropt.capture()

    #expect(cropt.quickAccess.layout == QuickAccessLayout(corner: .bottomLeft, size: .medium))
  }

  @Test("Another corner or size moves the Thumbnails that are already there")
  func changeWithThumbnails() async {
    let cropt = InMemoryCropt(screen: screen)
    await cropt.capture()

    cropt.controller.settings[.quickAccessCorner] = .topRight
    #expect(cropt.quickAccess.layout == QuickAccessLayout(corner: .topRight, size: .medium))

    cropt.controller.settings[.thumbnailSize] = .large
    #expect(cropt.quickAccess.layout == QuickAccessLayout(corner: .topRight, size: .large))
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  @Test("The corner and the size are kept after a restart")
  func kept() async {
    let before = InMemoryCropt(screen: screen, settings: store)
    before.controller.settings[.quickAccessCorner] = .topLeft
    before.controller.settings[.thumbnailSize] = .small

    let after = InMemoryCropt(screen: screen, settings: store)
    await after.capture()

    #expect(after.quickAccess.layout == QuickAccessLayout(corner: .topLeft, size: .small))
  }

  @Test("The preview is sharp on a Retina display at the largest size")
  func sharpPreview() async throws {
    let cropt = InMemoryCropt(screen: screen)

    let size = CGSize(width: 1000, height: 200)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))

    let preview = try #require(cropt.quickAccess.thumbnails.first?.preview)
    let card = QuickAccessLayout(size: .large).frames(
      count: 1, in: CGRect(x: 0, y: 0, width: 1000, height: 800))[0]
    #expect(CGFloat(preview.width) == card.width, "Nothing is made smaller, and the rest is cut")
    #expect(preview.height == 200)
  }
}
