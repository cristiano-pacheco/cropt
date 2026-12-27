import AppKit
import CroptCore
import SwiftUI

/// The settings window, with one tab for each `SettingsTab`.
@MainActor
final class SettingsWindow: SettingsPresenting {
  /// Gives the tabs. Set it before the user can open the window.
  var makeTabs: (() -> [SettingsTab])?

  private let application: NSApplication
  private var window: NSWindow?

  init(application: NSApplication) {
    self.application = application
  }

  func showSettings() {
    let window = window ?? makeWindow()
    self.window = window
    // A menu bar app is never in front by itself.
    application.activate()
    window.makeKeyAndOrderFront(nil)
  }

  private func makeWindow() -> NSWindow {
    // Stops debug builds only: `AppDelegate` sets the tabs when the app starts.
    assert(makeTabs != nil, "The settings window has no tabs")
    let tabs = NSTabViewController()
    tabs.tabStyle = .toolbar
    tabs.tabViewItems = (makeTabs?() ?? []).map { tab in
      let item = NSTabViewItem(viewController: tab.makeViewController())
      item.label = tab.title
      item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil)
      return item
    }

    let window = NSWindow(contentViewController: tabs)
    window.styleMask = [.titled, .closable, .miniaturizable]
    window.toolbarStyle = .preference
    // Always light with dark text, whatever the system theme.
    window.appearance = NSAppearance(named: .aqua)
    window.isReleasedWhenClosed = false
    window.center()
    return window
  }
}

/// One tab of the settings window.
@MainActor
struct SettingsTab {
  let title: String
  /// The name of the SF Symbol above the title.
  let symbol: String
  private let content: AnyView

  init(_ title: String, symbol: String, @ViewBuilder content: () -> some View) {
    self.title = title
    self.symbol = symbol
    self.content = AnyView(content())
  }

  fileprivate func makeViewController() -> NSViewController {
    let controller = NSHostingController(
      rootView:
        content
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 500))
    // The window follows the height of the open tab.
    controller.sizingOptions = .preferredContentSize
    controller.title = title
    return controller
  }
}
