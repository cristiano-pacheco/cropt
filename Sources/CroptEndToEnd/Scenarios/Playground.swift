import AppKit
import SwiftUI

/// One of each control that a later screen of Cropt may use.
struct Playground: View {
  @MainActor @Observable
  final class Model {
    var isHovered = false
    var chosen = "First"
    var isOpen = false
    var isInsideClicked = false
    var amount = 0.5
    var text = ""
  }

  @Bindable private var model: Model

  private init(_ model: Model) { self.model = model }

  /// Shows it in a window with the keyboard.
  static func open() -> (window: NSWindow, model: Model) {
    let model = Model()
    let window = NSWindow(contentViewController: NSHostingController(rootView: Playground(model)))
    window.title = "Playground"
    window.isReleasedWhenClosed = false
    window.makeKeyAndOrderFront(nil)
    return (window, model)
  }

  /// Waits for the popover that "Open" shows.
  static func popover(of window: NSWindow, _ user: User) async throws -> NSWindow {
    try await user.find("the popover") {
      user.windows.first { $0 !== window && $0.controls.contains { $0.isCalled("Inside") } }
    }
  }

  var body: some View {
    VStack(spacing: 20) {
      Text("Hover here").onHover { model.isHovered = $0 }
      Menu("Kinds") {
        Button("First") { model.chosen = "First" }
        Button("Second") { model.chosen = "Second" }
      }
      Button("Open") { model.isOpen = true }
        .popover(isPresented: $model.isOpen) {
          Button("Inside") { model.isInsideClicked = true }.padding(20)
        }
      Slider(value: $model.amount) { Text("Amount") }.labelsHidden()
      TextField("Name", text: $model.text)
    }
    .padding(20)
    .frame(width: 300)
  }
}
