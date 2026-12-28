import AppKit
import CroptCore

@testable import CroptApp

extension User {
  /// An area that every size of Thumbnail and Editor can show as a whole.
  static let usualArea = CGRect(x: 200, y: 150, width: 600, height: 400)

  /// Captures `area`, in points from the top left corner of the screen, and waits for the
  /// Thumbnail. Returns what the Capture has to look like.
  func captureArea(
    _ area: CGRect = usualArea, file: String = #fileID, line: Int = #line
  ) async throws -> Picture {
    let count = thumbnails.count
    try await chooseFromMenuBar("Capture Area", file: file, line: line)
    try await selectArea(area, file: file, line: line)
    try await wait(for: "the Thumbnail of the new Capture", file: file, line: line) {
      thumbnails.count == count + 1
    }
    return mac.screen.picture(at: area)
  }

  /// Clicks Edit in the newest Thumbnail, and waits until its Editor has the keyboard.
  func edit(file: String = #fileID, line: Int = #line) async throws -> EditorPage {
    let open = editorWindows
    let thumbnail = try await find("a Thumbnail", file: file, line: line) { thumbnails.last }
    try await click("Edit", in: thumbnail, file: file, line: line)
    let window = try await find("a new Editor with the keyboard", file: file, line: line) {
      editorWindows.first { $0.isKeyWindow && !open.contains($0) }
    }
    return try EditorPage(window, user: self)
  }

  /// Drags over `area` in the selection that is open.
  func selectArea(_ area: CGRect, file: String = #fileID, line: Int = #line) async throws {
    let panel = try await selectionPanel(file: file, line: line)
    step("select \(area)")
    await drag(
      from: place(CGPoint(x: area.minX, y: area.minY)),
      to: place(CGPoint(x: area.maxX, y: area.maxY)), in: panel)
  }

  /// Waits for the panel that covers the screen while the user selects.
  func selectionPanel(file: String = #fileID, line: Int = #line) async throws -> NSWindow {
    try await find("the selection", file: file, line: line) {
      windows.first { $0 is SelectionPanel && $0.isKeyWindow }
    }
  }

  /// Turns a point from the top left corner of the screen into one from the bottom left corner.
  func place(_ point: CGPoint) -> CGPoint {
    CGPoint(x: point.x, y: QuietMac.screenFrame.height - point.y)
  }
}
