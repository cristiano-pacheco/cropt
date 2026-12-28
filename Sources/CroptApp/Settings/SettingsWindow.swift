import AppKit
import CroptCore
import SwiftUI

/// The settings window, with one tab for each `SettingsTab`.
@MainActor
final class SettingsWindow: SettingsPresenting {
  /// Gives the tabs. Set it before the user can open the window.
  var makeTabs: (() -> [SettingsTab])?

  private let application: NSApplication
  private let height = SettingsHeight()
  private var window: NSWindow?

  init(application: NSApplication) {
    self.application = application
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  func showSettings() {
    let window = window ?? makeWindow()
    self.window = window
    limitHeight(of: window)
    application.bringToFront(window)
  }

  @objc private func displaysChanged() {
    if let window { limitHeight(of: window) }
  }

  /// Keeps every tab on the smallest display, because the user can move the window to any of them.
  private func limitHeight(of window: NSWindow) {
    let heights = NSScreen.screens.map(\.visibleFrame.height)
    guard let smallest = heights.min() else { return }
    let titleAndTabs = window.frame.height - window.contentLayoutRect.height
    height.limit = max(200, smallest - titleAndTabs)
  }

  /// Another tab can be taller, and the window grows downwards.
  @objc private func windowResized() {
    guard let window, let area = window.screen?.visibleFrame, window.frame.minY < area.minY else {
      return
    }
    window.setFrameOrigin(CGPoint(x: window.frame.minX, y: area.minY))
  }

  private func makeWindow() -> NSWindow {
    // Stops debug builds only: `AppDelegate` sets the tabs when the app starts.
    assert(makeTabs != nil, "The settings window has no tabs")
    let tabs = NSTabViewController()
    tabs.tabStyle = .toolbar
    tabs.tabViewItems = (makeTabs?() ?? []).map { tab in
      let item = NSTabViewItem(viewController: tab.makeViewController(height: height))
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
    // Only Cropt decides when this window opens.
    window.isRestorable = false
    window.center()
    NotificationCenter.default.addObserver(
      self, selector: #selector(windowResized), name: NSWindow.didResizeNotification,
      object: window)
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

  fileprivate func makeViewController(height: SettingsHeight) -> NSViewController {
    let controller = NSHostingController(
      rootView:
        content
        .formStyle(.grouped)
        .modifier(HeightLimited(height: height))
        .frame(width: 500))
    // The window follows the height of the open tab.
    controller.sizingOptions = .preferredContentSize
    controller.title = title
    return controller
  }
}
