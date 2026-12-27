import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Scrolling Capture")
struct ScrollingCaptureTests {
  private let screen = InMemoryScreen()
  private let cropt: InMemoryCropt
  private static let area = AreaSelection(
    display: Display(id: 1, size: CGSize(width: 500, height: 500), scale: 1),
    rect: CGRect(x: 0, y: 0, width: 160, height: 120))

  init() {
    cropt = InMemoryCropt(screen: screen, tallestScrollingCapture: 300)
  }

  /// Shows `windows` one after another, chooses Finish after the last, and gives the image.
  private func join(_ windows: [ScrollingPage]) async throws -> ScrollingPage {
    try await scroll(through: windows, then: .finish)
    return try ScrollingPage(try await cropt.copyNewestThumbnail())
  }

  private func scroll(
    through windows: [ScrollingPage], then choice: ScrollingChoice
  ) async throws {
    screen.scrolling = try windows.map { try $0.image() }
    cropt.user.selection = Self.area
    let controls = cropt.scrollingControls
    controls.decide = { _ in controls.progress.count == windows.count ? choice : nil }
    await cropt.controller.perform(.captureScrolling)
  }

  @Test("Overlapping parts of a page give the page back")
  func joinsPage() async throws {
    let page = ScrollingPage.text(lines: 30)

    let result = try await join([0, 7, 30, 70, 71, 140].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 260))
  }

  @Test("Pure black on pure white joins")
  func largestContrast() async throws {
    var page = ScrollingPage.text(lines: 30)
    page.rows = page.rows.map { $0.map { $0 == ScrollingPage.white ? $0 : 0 } }

    let result = try await join([0, 7, 50, 90].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 210))
  }

  @Test("A frame without movement adds nothing")
  func withoutMovement() async throws {
    let page = ScrollingPage.text(lines: 30)

    let result = try await join([0, 0, 40, 40, 40].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 160))
    #expect(!showedWarning)
  }

  @Test("Scrolling back does not repeat what is already there")
  func scrollingBack() async throws {
    let page = ScrollingPage.text(lines: 30)

    let result = try await join([0, 40, 80, 60, 25, 0, 45, 90, 120].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 240))
    #expect(!showedWarning)
  }

  @Test("Scrolling above the starting point adds nothing")
  func scrollingAboveTheStart() async throws {
    let page = ScrollingPage.text(lines: 30)

    let result = try await join([100, 60, 20, 70, 130].map { page.window(at: $0) })

    #expect(result == page.window(at: 100, height: 150))
  }

  // MARK: Content that is hard to join

  @Test("Repeated lines join when something among them is unique")
  func repeatedContent() async throws {
    let page =
      ScrollingPage.repeatedLine(4) + .text(lines: 2) + .repeatedLine(5) + .text(lines: 2, seed: 2)
      + .repeatedLine(4)

    let result = try await join(stride(from: 0, through: 180, by: 6).map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 300))
  }

  @Test("Lines that are all the same give a warning, not a guess")
  func onlyRepeatedContent() async throws {
    let page = ScrollingPage.repeatedLine(30)

    let result = try await join([0, 5].map { page.window(at: $0) })

    #expect(result == page.window(at: 0))
    #expect(isWarningNow)
  }

  @Test("A list whose lines differ only in a small number joins")
  func numberedList() async throws {
    let page = ScrollingPage.numberedLines(30)

    let result = try await join([0, 7, 25, 43, 90].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 210))
  }

  @Test("A jump in such a list gives a warning", arguments: [126, 180, 187, 270])
  func jumpInNumberedList(distance: Int) async throws {
    let page = ScrollingPage.numberedLines(30)

    let result = try await join([0, distance].map { page.window(at: $0) })

    #expect(result == page.window(at: 0))
    #expect(isWarningNow)
  }

  @Test("A fixed header appears once, at the top")
  func fixedHeader() async throws {
    let page = ScrollingPage.text(lines: 30)
    let header = ScrollingPage.text(lines: 1, seed: 9) + .block(0x3366CC, height: 6)

    let result = try await join(
      [0, 10, 50, 85, 130].map { page.window(at: $0).covered(by: header, row: 0) })

    #expect(result == page.window(at: 0, height: 250).covered(by: header, row: 0))
  }

  @Test("A fixed footer appears once, at the bottom")
  func fixedFooter() async throws {
    let page = ScrollingPage.text(lines: 30)
    let footer = ScrollingPage.block(0x3366CC, height: 6) + .text(lines: 1, seed: 9)

    let result = try await join(
      [0, 10, 50, 85, 130].map { page.window(at: $0).covered(by: footer, row: 96) })

    #expect(result == page.window(at: 0, height: 250).covered(by: footer, row: 226))
  }

  @Test("A fixed header and footer together appear once each")
  func fixedHeaderAndFooter() async throws {
    let page = ScrollingPage.text(lines: 30)
    let bar = ScrollingPage.block(0x3366CC, height: 14)

    let result = try await join(
      [0, 10, 40, 75].map {
        page.window(at: $0).covered(by: bar, row: 0).covered(by: bar, row: 106)
      })

    #expect(
      result == page.window(at: 0, height: 195).covered(by: bar, row: 0).covered(by: bar, row: 181))
  }

  @Test("A floating button near the bottom is not repeated")
  func floatingButton() async throws {
    let page = ScrollingPage.text(lines: 30)
    let button = ScrollingPage.block(0xCC3333, width: 40, height: 12)

    let result = try await join(
      stride(from: 0, through: 90, by: 9).map {
        page.window(at: $0).covered(by: button, row: 100, column: 110)
      })

    #expect(
      result == page.window(at: 0, height: 210).covered(by: button, row: 190, column: 110))
  }

  @Test("A round floating button leaves no pieces behind")
  func roundButton() async throws {
    let page = ScrollingPage.text(lines: 30)
    // Its first rows are narrow, as in a circle.
    let covered = { (view: ScrollingPage, row: Int) in
      view.covered(by: .block(0xCC3333, width: 20, height: 2), row: row, column: 100)
        .covered(by: .block(0xCC3333, width: 60, height: 6), row: row + 2, column: 80)
    }

    let result = try await join([0, 20, 40, 60].map { covered(page.window(at: $0), 95) })

    #expect(result == covered(page.window(at: 0, height: 180), 155))
  }

  @Test("A blank footer does not erase the short lines it covered")
  func blankFooterOverShortLines() async throws {
    var page = ScrollingPage.block(ScrollingPage.white, height: 540)
    let marks = ScrollingPage.text(lines: 30, width: 14, seed: 5)
    page = page.covered(by: marks, row: 0, column: 2)
    let footer = ScrollingPage.block(ScrollingPage.white, height: 30)

    let result = try await join(
      stride(from: 0, through: 60, by: 12).map { page.window(at: $0).covered(by: footer, row: 90) })

    #expect(result == page.window(at: 0, height: 180).covered(by: footer, row: 150))
  }

  @Test("A tall footer is not left in the middle after a large step")
  func tallFooterWithLargeStep() async throws {
    let page = ScrollingPage.text(lines: 60)
    let footer = ScrollingPage.block(0x3366CC, height: 40)
    let views = [0, 45, 90].map { top in
      page.window(at: top).covered(by: footer, row: 80)
    }

    let result = try await join(views)

    #expect(result == page.window(at: 0, height: 210).covered(by: footer, row: 170))
  }

  @Test("A jump inside a pane between fixed text gives a warning")
  func jumpBetweenFixedText() async throws {
    let page = ScrollingPage.text(lines: 60)
    let top = ScrollingPage.text(lines: 2, seed: 8).window(at: 0, height: 36)
    let bottom = ScrollingPage.text(lines: 3, seed: 9).window(at: 0, height: 44)
    let views = [0, 5, 10, 700].map { offset in
      ScrollingPage(rows: top.rows + page.window(at: offset, height: 40).rows + bottom.rows)
    }

    _ = try await join(views)

    #expect(isWarningNow)
  }

  @Test("A very narrow area joins, and warns about a jump")
  func narrowArea() async throws {
    let page = ScrollingPage.text(lines: 60, width: 20)

    let result = try await join([0, 20, 60, 700].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 180))
    #expect(isWarningNow)
  }

  @Test("A blinking cursor does not stop the joining")
  func blinkingCursor() async throws {
    let page = ScrollingPage.text(lines: 30)
    let cursor = ScrollingPage.block(0, width: 2, height: 12)
    let withCursor = page.covered(by: cursor, row: 72, column: 50)

    let result = try await join([
      page.window(at: 0), withCursor.window(at: 0), page.window(at: 20), withCursor.window(at: 41),
      page.window(at: 60),
    ])

    #expect(result == page.window(at: 0, height: 180))
    #expect(!showedWarning)
  }

  @Test("A scroll bar that moves by itself does not stop the joining")
  func scrollBar() async throws {
    let page = ScrollingPage.text(lines: 30)
    let bar = ScrollingPage.block(0x808080, width: 7, height: 40)

    let result = try await join([
      page.window(at: 0), page.window(at: 20).covered(by: bar, row: 5, column: 151),
      page.window(at: 50).covered(by: bar, row: 14, column: 151),
      page.window(at: 80).covered(by: bar, row: 23, column: 151),
    ])

    #expect(result == page.window(at: 0, height: 200))
    #expect(!showedWarning)
  }

  @Test("One line that moves on a blank page is not lost")
  func sparsePage() async throws {
    let page =
      ScrollingPage.block(ScrollingPage.white, height: 60) + .text(lines: 1)
      + .block(ScrollingPage.white, height: 60) + .text(lines: 8, seed: 4)

    let result = try await join(stride(from: 0, through: 120, by: 6).map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 240))
  }

  // MARK: Warnings

  @Test("A jump without overlap gives a warning and keeps the last good image")
  func jump() async throws {
    let page = ScrollingPage.text(lines: 60)

    let result = try await join([0, 50, 400].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 170))
    #expect(isWarningNow)
    #expect(
      cropt.scrollingControls.progress.filter(\.canChoose).map(\.dimensions) == [
        "160 × 120", "160 × 170", "160 × 170",
      ])
  }

  @Test("Scrolling back after a jump goes on where the image ended")
  func recovery() async throws {
    let page = ScrollingPage.text(lines: 60)

    let result = try await join([0, 50, 400, 300, 90, 130].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 250))
    #expect(!isWarningNow)
  }

  @Test("The image stops growing at its limit, with a warning")
  func sizeLimit() async throws {
    let page = ScrollingPage.text(lines: 30)

    let result = try await join([0, 60, 120, 170, 200, 240].map { page.window(at: $0) })

    #expect(result == page.window(at: 0, height: 300))
    #expect(isWarningNow)
    #expect(
      cropt.scrollingControls.progress.last { $0.canChoose }?.message.contains("largest size")
        == true)
  }

  private var isWarningNow: Bool {
    cropt.scrollingControls.progress.last { $0.canChoose }?.isWarning == true
  }

  private var showedWarning: Bool {
    cropt.scrollingControls.progress.contains { $0.isWarning }
  }

  // MARK: Preview, Finish and Cancel

  @Test("The preview grows while the user scrolls")
  func preview() async throws {
    let page = ScrollingPage.text(lines: 30)

    try await scroll(through: [0, 30, 60].map { page.window(at: $0) }, then: .finish)

    let progress = cropt.scrollingControls.progress.filter(\.canChoose)
    #expect(progress.map(\.preview?.height) == [120, 150, 180])
    let latest = try #require(progress.last?.preview)
    #expect(try ScrollingPage(latest) == page.window(at: 0, height: 180))
  }

  @Test("Finish shows a Thumbnail and takes the controls away")
  func finish() async throws {
    try await scroll(through: [ScrollingPage.text(lines: 10).window(at: 0)], then: .finish)

    #expect(cropt.quickAccess.thumbnails.count == 1)
    #expect(cropt.scrollingControls.openArea == nil)
    #expect(cropt.scrollingControls.progress.last?.canChoose == false, "It says it is busy")
  }

  @Test("Cancel leaves nothing behind")
  func cancel() async throws {
    try await scroll(through: [ScrollingPage.text(lines: 10).window(at: 0)], then: .cancel)

    #expect(cropt.quickAccess.thumbnails.isEmpty)
    #expect(cropt.scrollingControls.openArea == nil)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("Escape during the selection shows no controls")
  func escape() async {
    cropt.user.selection = nil

    await cropt.controller.perform(.captureScrolling)

    #expect(cropt.scrollingControls.progress.isEmpty)
    #expect(cropt.quickAccess.thumbnails.isEmpty)
  }

  @Test("Asking for another capture does not disturb the one in progress")
  func oneAtATime() async throws {
    let page = ScrollingPage.text(lines: 30)
    screen.scrolling = [try page.window(at: 0).image(), try page.window(at: 40).image()]
    cropt.user.selection = Self.area
    let controls = cropt.scrollingControls
    let controller = cropt.controller
    controls.decide = { _ in
      guard controls.progress.count == 2 else { return nil }
      Task {
        await controller.perform(.captureScrolling)
        await controller.perform(.captureArea)
        #expect(controls.openArea != nil)
        controls.userChooses(.finish)
      }
      return nil
    }

    await controller.perform(.captureScrolling)

    #expect(cropt.user.timesAskedToSelect == 1)
    #expect(cropt.quickAccess.thumbnails.count == 1)
  }

  // MARK: Failures

  @Test("When macOS stops the frames, the user is told and can keep the image")
  func interrupted() async throws {
    let page = ScrollingPage.text(lines: 30)
    screen.scrollingFailure = .failed
    screen.scrolling = [try page.window(at: 0).image(), try page.window(at: 40).image()]
    cropt.user.selection = Self.area
    cropt.scrollingControls.decide = { $0.message.contains("stopped") ? .finish : nil }

    await cropt.controller.perform(.captureScrolling)

    let result = try ScrollingPage(try await cropt.copyNewestThumbnail())
    #expect(result == page.window(at: 0, height: 160))
  }

  @Test("Without any frame, the user is told and nothing stays on screen")
  func failsAtOnce() async throws {
    screen.scrollingFailure = .failed
    try await scroll(through: [], then: .finish)
    #expect(cropt.user.messages.map(\.title) == ["Cropt could not capture the screen"])
    #expect(cropt.scrollingControls.openArea == nil)
  }

  @Test("Without the permission, Cropt asks for it")
  func permission() async throws {
    screen.scrollingFailure = .permissionDenied
    try await scroll(through: [], then: .finish)
    #expect(
      cropt.user.messages.map(\.title) == ["Cropt needs your permission to capture the screen"])
  }

  // MARK: Starting

  @Test("The menu and Option+Shift+6 start it")
  func start() throws {
    let item = try #require(
      cropt.controller.menuItems.first { $0.title == "Capture Scrolling Content" })
    #expect(item.command == .captureScrolling)
    #expect(item.shortcut?.key == "6")
    #expect(item.shortcut?.modifiers == [.option, .shift])
    #expect(
      cropt.controller.globalShortcuts.contains {
        $0.command == .captureScrolling && $0.keys == item.shortcut
      })
  }
}
