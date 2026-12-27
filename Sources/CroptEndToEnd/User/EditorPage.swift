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

  func drag(from start: CGPoint, to end: CGPoint) async {
    user.step("drag on the image from \(start) to \(end)")
    await user.drag(from: place(of: start), to: place(of: end), in: window)
  }

  func click(at point: CGPoint, times: Int = 1) async {
    user.step("click the image at \(point)")
    await user.click(at: place(of: point), in: window, times: times)
  }

  /// Presses the button at `point` and holds it, until `user.release`.
  func press(at point: CGPoint) { user.press(at: place(of: point), in: window) }
  func move(to point: CGPoint) { user.move(to: place(of: point)) }

  /// Where a point of the image is on the screen.
  func place(of point: CGPoint) -> CGPoint {
    window.convertPoint(toScreen: canvas.convert(canvas.viewPoint(of: point), to: nil))
  }
}
