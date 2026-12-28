import AppKit

/// Finds out in which Editors the user works, and tells when that changes.
///
/// An Editor keeps the focus while it lends the keyboard to a popover, a question or a panel of
/// Cropt, and while the user selects what to capture. So this looks at the whole application, and
/// again after every change.
@MainActor
final class EditorFocus {
  /// Called when the user starts or stops working in an Editor. `contains` says which.
  var changed: ((EditorWindow) -> Void)?

  /// macOS takes the keyboard from one window before it gives it to the next.
  private static let delay = Duration.milliseconds(150)

  private let application: NSApplication
  /// Those that have the focus, as told to `changed`.
  private var focused: Set<ObjectIdentifier> = []
  private var windows: [EditorWindow] = []
  private var check: Task<Void, Never>?

  init(application: NSApplication) {
    self.application = application
    for name in [
      NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
      NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
    ] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(keyboardMoved), name: name, object: nil)
    }
  }

  /// `window` is about to get the keyboard. If macOS refuses, `changed` says so.
  func expect(_ window: EditorWindow) {
    if !windows.contains(window) { windows.append(window) }
    focused.insert(ObjectIdentifier(window))
    checkSoon()
  }

  func forget(_ window: EditorWindow) {
    windows.removeAll { $0 === window }
    focused.remove(ObjectIdentifier(window))
  }

  func contains(_ window: EditorWindow) -> Bool { focused.contains(ObjectIdentifier(window)) }

  @objc private func keyboardMoved() {
    // Coming back counts at once. Leaving has to last.
    for window in windows where window.isKeyWindow { set(window, hasFocus: true) }
    checkSoon()
  }

  private func checkSoon() {
    check?.cancel()
    check = Task { [weak self] in
      try? await Task.sleep(for: Self.delay)
      guard !Task.isCancelled else { return }
      self?.checkNow()
    }
  }

  private func checkNow() {
    // A question or a selection borrows the keyboard. When it ends, the keyboard moves again.
    guard application.modalWindow == nil, !(application.keyWindow is SelectionPanel) else { return }
    for window in windows { set(window, hasFocus: hasKeyboard(window)) }
  }

  /// Whether `window` or one of its popovers and sheets has the keyboard.
  private func hasKeyboard(_ window: EditorWindow) -> Bool {
    var current = application.keyWindow
    while let one = current {
      if one === window { return true }
      current = one.sheetParent ?? one.parent
    }
    return false
  }

  private func set(_ window: EditorWindow, hasFocus: Bool) {
    let id = ObjectIdentifier(window)
    guard focused.contains(id) != hasFocus else { return }
    if hasFocus { focused.insert(id) } else { focused.remove(id) }
    changed?(window)
  }
}
