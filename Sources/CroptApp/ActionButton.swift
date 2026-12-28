import AppKit

/// A button that works on the first click, although its window never takes the keyboard.
class ActionButton: NSButton {
  var clicked: (() -> Void)?

  /// Draws the SF Symbol called `symbol` instead of the title, which becomes the tooltip and what
  /// VoiceOver says.
  func showIcon(_ symbol: String) {
    toolTip = title
    setAccessibilityLabel(title)
    contentTintColor = DesignColor.text.nsColor
    // Without its icon, the button still shows its title.
    guard let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) else {
      return
    }
    image = icon
    imagePosition = .imageOnly
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func sendAction(_ action: Selector?, to target: Any?) -> Bool {
    // The second click of a double click would save a second file.
    if let event = NSApp.currentEvent, event.type == .leftMouseUp, event.clickCount > 1 {
      return true
    }
    clicked?()
    return true
  }
}
