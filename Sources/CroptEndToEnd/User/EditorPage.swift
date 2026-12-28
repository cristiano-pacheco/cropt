import AppKit
import CroptCore

@testable import CroptApp

/// The window of an Editor, with places measured on its image.
///
/// Points are in pixels of the original image, from its top left corner.
@MainActor
struct EditorPage {
  let window: NSWindow
  private let canvas: EditorCanvas
  private let user: User

  init(_ window: NSWindow, user: User) throws {
    guard let canvas = window.allViews.lazy.compactMap({ $0 as? EditorCanvas }).first else {
      throw Failure("the Editor has no canvas")
    }
    self.window = window
    self.canvas = canvas
    self.user = user
  }

  /// Chooses the tool called `name` by clicking its button.
  func choose(_ name: String, file: String = #fileID, line: Int = #line) async throws {
    try await user.click(name, in: window, file: file, line: line)
  }

  func drag(
    from start: CGPoint, to end: CGPoint, file: String = #fileID, line: Int = #line
  ) async throws {
    user.step("drag on the image from \(start) to \(end)")
    try checkVisible(start, file: file, line: line)
    await user.drag(from: place(of: start), to: place(of: end), in: window)
  }

  func click(
    at point: CGPoint, times: Int = 1, file: String = #fileID, line: Int = #line
  ) async throws {
    user.step("click the image at \(point)")
    try checkVisible(point, file: file, line: line)
    await user.click(at: place(of: point), in: window, times: times)
  }

  /// Chooses from the menu that a right click at `point` opens.
  func choose(
    _ item: String, at point: CGPoint, file: String = #fileID, line: Int = #line
  ) async throws {
    user.step("choose “\(item)” from the menu at \(point)")
    try checkVisible(point, file: file, line: line)
    user.mac.menus.choice = item
    await user.click(at: place(of: point), in: window, button: .right)
    guard user.mac.menus.choice == nil else {
      throw Failure("a right click opened no menu", file: file, line: line)
    }
  }

  /// Presses the button at `point` and holds it, until `user.release`.
  func press(at point: CGPoint, file: String = #fileID, line: Int = #line) throws {
    try checkVisible(point, file: file, line: line)
    user.press(at: place(of: point), in: window)
  }

  func move(to point: CGPoint) { user.move(to: place(of: point)) }

  /// Where a point of the image is on the screen.
  func place(of point: CGPoint) -> CGPoint {
    window.convertPoint(toScreen: canvas.convert(canvas.viewPoint(of: point), to: nil))
  }

  /// A large image does not fit in the window, and nobody can click what is outside.
  private func checkVisible(_ point: CGPoint, file: String, line: Int) throws {
    // A drag may start just outside the image.
    guard !canvas.visibleRect.contains(canvas.viewPoint(of: point)) else { return }
    throw Failure("the point \(point) of the image is not in the window", file: file, line: line)
  }
}
