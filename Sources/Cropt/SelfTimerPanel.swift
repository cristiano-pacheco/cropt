import AppKit
import CroptCore

/// Shows the seconds left of a Self-Timer at the bottom of the display.
///
/// The panel never takes the keyboard and only its text changes while it is open, so the app in use
/// stays in front and its menus stay open.
@MainActor
final class SelfTimerPanel: SelfTimerPresenting {
  /// The space between the panel and the Dock, or the bottom of the display.
  private static let margin: CGFloat = 24

  private var panel: NSPanel?
  private var view: SelfTimerView?
  private let hotKeys: HotKeys
  private var escape: HotKeys.ID?

  init(hotKeys: HotKeys) {
    self.hotKeys = hotKeys
  }

  func open(on display: Display, secondsLeft: Int, cancel: @escaping () -> Void) {
    close()
    // When the display was just unplugged, the user can still cancel on another one.
    let screen = NSScreen.screens.first { $0.displayID == display.id } ?? NSScreen.screens.first
    guard let visible = screen?.visibleFrame else { return }

    // Only while the user can see what Escape cancels, because the app in use does not get it.
    escape = hotKeys.listen(for: .escape, pressed: cancel)
    let view = SelfTimerView(escapeCancels: escape != nil, cancel: cancel)
    self.view = view
    view.show(secondsLeft: secondsLeft)

    let size = view.fittingSize
    // The bottom left belongs to Quick Access, and menus open from the top.
    let frame = CGRect(
      x: (visible.midX - size.width / 2).rounded(), y: visible.minY + Self.margin,
      width: size.width, height: size.height)
    let panel = FloatingPanel(frame: frame)
    panel.title = "Self-Timer"
    panel.contentView = view
    panel.hasShadow = true
    // Stays visible when the user opens a menu over it.
    panel.level = NSWindow.Level(NSWindow.Level.popUpMenu.rawValue + 1)
    self.panel = panel
    panel.orderFrontRegardless()
  }

  func show(secondsLeft: Int) {
    view?.show(secondsLeft: secondsLeft)
  }

  func close() {
    if let escape { hotKeys.stopListening(escape) }
    escape = nil
    panel?.close()
    panel = nil
    view = nil
  }
}
