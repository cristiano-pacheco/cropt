import AppKit
import SwiftUI

extension Scenario {
  /// These are about the tests and not about Cropt: that they leave this Mac alone, and that the
  /// quiet mode can do what a scenario may need.
  static let safety = [
    Scenario("A scenario cannot touch what belongs to the person at this Mac") { user in
      let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
      let copiesOfCropt = realCopiesOfCropt
      let icons = menuBarIcons

      // Everything that Cropt does with this Mac, in one go.
      _ = try await user.captureArea()
      try await user.click("Copy", in: user.thumbnail())
      try await user.click("Save", in: user.thumbnail())
      _ = try await user.savedPicture()
      let editor = try await user.edit()
      try check(editor.window.isKeyWindow, "the Editor has the keyboard of the test")
      try user.checkRealMac()

      try check(NSPasteboard.general.name != .general, "the clipboard is that of the test")
      try check(menuBarIcons, is: icons, "the number of icons in the menu bar")
      try check(realCopiesOfCropt, is: copiesOfCropt, "the running copies of Cropt")
      if ProcessInfo.processInfo.environment["CI"] != nil {
        // On the Mac of a developer, that is the developer.
        let now = NSWorkspace.shared.frontmostApplication?.processIdentifier
        try check(now == front, "the same app is in front")
      }

      // And what Cropt could do by mistake, macOS refuses.
      let home = FileManager.default.homeDirectoryForCurrentUser
      for folder in ["", "Desktop", "Library/Preferences"] {
        let file = home.appending(path: folder).appending(component: "cropt-e2e-\(UUID())")
        try checkRefused("a file in “~/\(folder)”") { try Data().write(to: file) }
      }
      let name = "cropt-e2e-\(UUID())"
      UserDefaults.standard.set(true, forKey: name)
      let isWritten = CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
      UserDefaults.standard.removeObject(forKey: name)
      try check(!isWritten, "macOS refuses a change of the settings")
    },

    Scenario("Hover, menus, popovers, sliders and typing work in SwiftUI views") { user in
      let model = Playground.Model()
      let window = NSWindow(contentViewController: NSHostingController(rootView: Playground(model)))
      window.title = "Playground"
      window.isReleasedWhenClosed = false
      window.makeKeyAndOrderFront(nil)

      try await user.hover(over: "Hover here", in: window)
      try await user.wait(for: "the hover") { model.isHovered }
      try await user.hover(over: "Open", in: window)
      try await user.wait(for: "the end of the hover") { !model.isHovered }

      try await user.click("Kinds", in: window, choosing: "Second")
      try check(model.chosen, is: "Second", "the choice in the menu")

      try await user.click("Open", in: window)
      let popover = try await user.find("the popover") {
        user.windows.first { $0 !== window && $0.controls.contains { $0.isCalled("Inside") } }
      }
      try await user.click("Inside", in: popover)
      try check(model.isInsideClicked, "a click in the popover arrives")
      try user.checkRealMac()
      await user.press(.escape)
      try await user.wait(for: "the popover to close") { !popover.isVisible }

      let slider = try await user.control("Amount", in: window)
      await user.drag(
        from: slider.center, to: CGPoint(x: slider.frame.maxX + 20, y: slider.center.y), in: window)
      try check(model.amount, is: 1, "the slider")

      try await user.click("Name", in: window)
      await user.type("Olá")
      try check(model.text, is: "Olá", "the text")
      window.close()
    },
  ]

  private static func checkRefused(_ what: String, _ body: () throws -> Void) throws {
    do {
      try body()
    } catch {
      return
    }
    throw Failure("macOS allowed \(what), so a scenario could change something of the user")
  }

  @MainActor private static var realCopiesOfCropt: Set<pid_t> {
    Set(
      NSWorkspace.shared.runningApplications
        .filter { $0.localizedName == "Cropt" }.map(\.processIdentifier))
  }

  /// How many windows of this process are in the menu bar.
  @MainActor private static var menuBarIcons: Int {
    NSApp.windows.count { $0.level == .statusBar && $0.className.contains("StatusBar") }
  }
}

/// One of each control that a later screen of Cropt may use.
private struct Playground: View {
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

  init(_ model: Model) { self.model = model }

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
