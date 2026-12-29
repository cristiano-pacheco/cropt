import AppKit

/// Something in a window that has a name for VoiceOver, such as a button.
///
/// Scenarios find controls only this way. So each one that a scenario uses is known to have a name
/// that VoiceOver can say.
@MainActor
struct Control {
  let name: String
  /// Where it is on the screen.
  let frame: CGRect
  let isEnabled: Bool
  let value: Any?
  /// Whether it is only a text. The text beside a switch has the same name as the switch.
  let isText: Bool
  fileprivate let element: NSObject

  /// What VoiceOver calls this kind of control.
  var role: String? { element.answer("accessibilityRole") as? String }
  /// The tooltip.
  var help: String? { element.answer("accessibilityHelp") as? String }

  /// Whether VoiceOver calls it selected.
  var isSelected: Bool { element.answer("isAccessibilitySelected") as? Bool ?? false }

  fileprivate init?(_ element: NSObject) {
    // The picture of a button is not something to click by itself.
    guard !(element is NSImageCell) else { return nil }
    isText = element.answer("accessibilityRole") as? String == "AXStaticText"
    var names = ["accessibilityLabel", "accessibilityTitle", "accessibilityPlaceholderValue"].map {
      element.answer($0) as? String
    }
    if isText { names.append(element.answer("accessibilityValue") as? String) }
    // The text beside a switch or a menu is what VoiceOver calls it.
    let title = element.answer("accessibilityTitleUIElement") as? NSObject
    names.append(title?.answer("accessibilityLabel") as? String)
    names.append(title?.answer("accessibilityValue") as? String)
    guard let name = names.lazy.compactMap(\.self).first(where: { !$0.isEmpty }),
      let frame = (element.answer("accessibilityFrame") as? NSValue)?.rectValue,
      frame.width > 0, frame.height > 0
    else { return nil }
    self.name = name
    self.frame = frame
    self.element = element
    isEnabled = (element.answer("isAccessibilityEnabled") as? Bool) ?? true
    value = element.answer("accessibilityValue")
  }

  var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }

  /// Whether the user would call it `name`. A tool is called "Arrow", although its button says
  /// "Arrow (A)", and a picture is called by its first sentence.
  func isCalled(_ name: String) -> Bool {
    self.name == name || self.name.hasPrefix(name + " (") || self.name.hasPrefix(name + ".")
  }
}

extension NSWindow {
  /// Every control on screen, in the order of VoiceOver.
  var controls: [Control] {
    guard let contentView else { return [] }
    // The frame view has the title bar and the toolbar.
    var seen: Set<ObjectIdentifier> = []
    var found: [Control] = []
    unsafe contentView.superview?.collectControls(into: &found, seen: &seen)
    return found
  }

  /// The buttons and fields that VoiceOver has no name for, by the kind of their view.
  var namelessControls: [String] {
    var seen: Set<ObjectIdentifier> = []
    var found: [String] = []
    unsafe contentView?.superview?.collectNameless(into: &found, seen: &seen)
    return found
  }

  /// Every view, from back to front.
  var allViews: [NSView] {
    @MainActor func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
    return unsafe (contentView?.superview ?? contentView).map { views(in: $0) } ?? []
  }
}

@MainActor
extension NSObject {
  fileprivate func answer(_ name: String) -> Any? {
    responds(to: Selector(name)) ? value(forKey: name) : nil
  }

  fileprivate func collectNameless(into found: inout [String], seen: inout Set<ObjectIdentifier>) {
    guard seen.insert(ObjectIdentifier(self)).inserted else { return }
    if let view = self as? NSView, view.isHiddenOrHasHiddenAncestor { return }
    let roles = ["AXButton", "AXMenuButton", "AXPopUpButton", "AXTextField", "AXImage"]
    // macOS names the buttons of a window by their subrole.
    if let role = answer("accessibilityRole") as? String, roles.contains(role),
      answer("isAccessibilityElement") as? Bool == true,
      (answer("accessibilitySubrole") as? String ?? "").isEmpty, Control(self) == nil,
      !(self is NSCell)
    {
      found.append("\(role) \(Swift.type(of: self))")
    }
    let children = answer("accessibilityChildren") as? [NSObject] ?? []
    for child in children + ((self as? NSView)?.subviews ?? []) where !(child is NSWindow) {
      child.collectNameless(into: &found, seen: &seen)
    }
  }

  fileprivate func collectControls(into found: inout [Control], seen: inout Set<ObjectIdentifier>) {
    guard seen.insert(ObjectIdentifier(self)).inserted else { return }
    if let view = self as? NSView {
      if view.isHiddenOrHasHiddenAncestor || view.alphaValue == 0 { return }
    }
    if let control = Control(self) { found.append(control) }
    let children = answer("accessibilityChildren") as? [NSObject] ?? []
    let subviews = (self as? NSView)?.subviews ?? []
    for child in children + subviews where !(child is NSWindow) {
      child.collectControls(into: &found, seen: &seen)
    }
  }
}
