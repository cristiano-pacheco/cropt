import CoreGraphics
import CroptCore

/// Stands in for the person in front of the screen: drags, presses Escape and reads messages.
@MainActor
final class ScriptedUser: AreaSelecting, WindowSelecting, MessagePresenting {
  /// The area the user drags, or `nil` when the user presses Escape.
  var selection: AreaSelection?
  /// The window the user clicks, or `nil` when the user presses Escape.
  var windowSelection: WindowSelection?
  /// Whether the user chooses the button a message offers.
  var acceptsMessages = false
  /// Runs while the selection is on screen.
  var whileSelecting: (() async -> Void)?
  /// Runs while a message is on screen.
  var whileReading: (() async -> Void)?
  /// What the user sees during the selection, or `nil` when no selection is open.
  private(set) var aids: SelectionAids?
  private(set) var timesAskedToSelect = 0
  private(set) var messages: [AppMessage] = []

  func selectArea(with aids: SelectionAids) async -> AreaSelection? {
    timesAskedToSelect += 1
    self.aids = aids
    defer { self.aids = nil }
    await whileSelecting?()
    return selection
  }

  func selectWindow() async -> WindowSelection? {
    timesAskedToSelect += 1
    await whileSelecting?()
    return windowSelection
  }

  func present(_ message: AppMessage) async -> Bool {
    messages.append(message)
    await whileReading?()
    return acceptsMessages
  }
}
