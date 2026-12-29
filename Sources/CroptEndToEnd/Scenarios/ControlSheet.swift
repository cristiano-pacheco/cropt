import AppKit
import SwiftUI

@testable import CroptApp
@testable import CroptCore

/// Every control of `Design` in every state, to look at. The controls in the last column work.
struct ControlSheet: View {
  @MainActor @Observable
  final class Model {
    var tool = "Arrow"
    var color = "Red"
    var kind = "Straight"
    var clicks = 0
  }

  private static let states: [(String, ControlState)] = [
    ("Normal", .normal), ("Hover", .hover), ("Pressed", .pressed), ("Chosen", .chosen),
    ("Keyboard focus", .focused), ("Disabled", .disabled),
  ]
  @Bindable var model: Model
  var options = DisplayOptions()

  static func open() -> (window: NSWindow, model: Model) {
    let model = Model()
    let window = NSWindow(contentViewController: NSHostingController(rootView: Self(model: model)))
    window.title = "Controls"
    window.isReleasedWhenClosed = false
    window.setFrame(CGRect(x: 100, y: 200, width: 1120, height: 512), display: true)
    window.makeKeyAndOrderFront(nil)
    return (window, model)
  }

  var body: some View {
    HStack(alignment: .top, spacing: 40) {
      Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 18) {
        GridRow {
          Text("")
          ForEach(Self.states, id: \.0) { label($0.0) }
        }
        row("Pill", without: [.chosen]) { PillButton(title: "Save") {} }
        row("Main pill", without: [.chosen]) { PillButton(title: "Done", isPrimary: true) {} }
        row("Tool", without: []) { tool }
        row("Icon pill", without: [.chosen]) { IconPill(title: "Pin", symbol: "pin") {} }
        row("Style slot", without: []) { Slot(title: "", value: "", menu: colors) { dot(.red) } }
        row("Field", without: [.pressed, .chosen]) {
          TextField("", text: .constant("1120")).designField().frame(width: 72)
        }
        row("Popover row", without: []) { example }
        row("AppKit pill", without: [.chosen]) { AppKitPill().frame(width: 62, height: 28) }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      working
    }
    .padding(24)
    .frame(width: 1120, height: 480, alignment: .topLeading)
    .background(DesignColor.canvas)
    .environment(\.displayOptions, options)
  }

  private var working: some View {
    VStack(alignment: .leading, spacing: 18) {
      PopoverMenuView(menu: colors) { $0.choose() }.accessibilityHidden(true)
      HStack(spacing: 12) {
        PillButton(title: "Saved", symbol: "checkmark", symbolColor: .success) { model.clicks += 1 }
        PillButton(title: "Working", isWorking: true) { model.clicks += 100 }
      }
      TextField("Width", text: .constant("12a")).designField(isWrong: true).frame(width: 72)
      ToolCapsule(
        items: ["Line": "line.diagonal", "Arrow": "arrow.up.right", "Ellipse": "circle"]
          .sorted { $0.key < $1.key }.map { .init(id: $0.key, title: $0.key, symbol: $0.value) },
        chosen: model.tool
      ) { model.tool = $0 }
      HStack(spacing: 6) {
        Slot(title: "Colour", value: model.color, menu: colors) { dot(.red) }
        Slot(title: "Kind", value: model.kind, width: Metrics.wideSlotWidth, menu: kinds) {
          Image(systemName: "arrow.up.right")
        }
      }
    }
  }

  private func label(_ text: String) -> some View {
    Text(text).font(.design(Typeface.secondary)).foregroundStyle(DesignColor.textSecondary)
  }

  private func row(
    _ name: String, without missing: [ControlState],
    @ViewBuilder _ control: @escaping () -> some View
  ) -> some View {
    GridRow {
      label(name)
      ForEach(Self.states, id: \.0) { _, state in
        if missing.contains(state) {
          Text("")
        } else {
          control().environment(\.shownState, state).disabled(state == .disabled)
        }
      }
    }
  }

  private var tool: some View {
    ToolCapsule(
      items: [.init(id: 0, title: "Arrow", symbol: "arrow.up.right")], chosen: nil as Int?
    ) { _ in }
  }

  private var example: some View {
    PopoverRow(
      option: .init(title: "Row", example: { icon($0) }, choose: {})
    ) {}
    .frame(width: 104)
    .background(DesignColor.surface, in: RoundedRectangle(cornerRadius: Metrics.rowRadius))
  }

  private func icon(_ color: DesignColor) -> AnyView {
    AnyView(Image(systemName: "arrow.up.right").foregroundStyle(color))
  }

  private func dot(_ color: AnnotationColor) -> some View {
    Circle().fill(Color(cgColor: color.cgColor)).frame(width: 14, height: 14)
  }

  private var colors: PopoverMenu {
    PopoverMenu(
      layout: .grid(columns: 5),
      options: AnnotationColor.palette.map { name, color in
        .init(
          title: name, isChosen: name == model.color,
          example: { _ in AnyView(Circle().fill(Color(cgColor: color.cgColor))) },
          choose: { model.color = name })
      })
  }

  private var kinds: PopoverMenu {
    PopoverMenu(
      options: ["Tapered", "Straight", "Double"].map { name in
        .init(
          title: name, isChosen: name == model.kind, example: icon,
          choose: { model.kind = name })
      })
  }
}

private struct AppKitPill: NSViewRepresentable {
  func makeNSView(context: Context) -> PillActionButton {
    PillActionButton(title: "Copy", target: nil, action: nil)
  }

  func updateNSView(_ button: PillActionButton, context: Context) {
    button.isEnabled = context.environment.isEnabled
    button.shownState = context.environment.shownState
  }
}

extension Scenario {
  /// The controls that every screen of Cropt is made of.
  static let controls = [
    Scenario("The controls work with the pointer and the keyboard") { user in
      let (window, model) = ControlSheet.open()
      await user.settle()
      user.keepPicture(of: window, as: "states")

      try await user.click("Ellipse", in: window)
      try check(model.tool, is: "Ellipse", "the chosen tool")
      try await user.click("Saved", in: window)
      try await user.click("Working", in: window)
      try check(model.clicks, is: 1, "a button that works does nothing more")
      try check(
        await user.control("Working", in: window).name, is: "Working (in progress)",
        "what VoiceOver says of a button that works")

      try await user.click("Kind", in: window)
      user.keepPicture(of: window, as: "popover")
      try await user.click("Double", in: window)
      try check(model.kind, is: "Double", "a choice in a popover")
      try await user.wait(for: "the popover to close") {
        !window.controls.contains { $0.isCalled("Tapered") }
      }

      // The first arrow key goes to what is chosen, the next ones from there.
      try await user.click("Colour", in: window)
      for key in [User.Key.down, .down, .right, .enter] { await user.press(key) }
      try check(model.color, is: "Pink", "a choice with the arrow keys")

      try await user.click("Kind", in: window)
      await user.press(.escape)
      try await user.wait(for: "the popover to close") {
        !window.controls.contains { $0.isCalled("Tapered") }
      }
      try check(model.kind, is: "Double", "Escape chooses nothing")
      try user.checkRealMac()
      window.close()
    }
  ]
}
