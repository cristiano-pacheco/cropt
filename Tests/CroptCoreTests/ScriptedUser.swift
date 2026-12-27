import CoreGraphics
import CroptCore

/// Stands in for the person in front of the screen: drags, presses Escape and reads messages.
@MainActor
final class ScriptedUser: AreaSelecting, MessagePresenting {
  /// The area the user drags, or `nil` when the user presses Escape.
  var selection: AreaSelection?
  /// Whether the user chooses the button a message offers.
  var acceptsMessages = false
  /// Runs while the selection is on screen.
  var whileSelecting: (() async -> Void)?
  private(set) var timesAskedToSelect = 0
  private(set) var messages: [AppMessage] = []

  init(selection: AreaSelection? = nil) {
    self.selection = selection
  }

  func selectArea() async -> AreaSelection? {
    timesAskedToSelect += 1
    await whileSelecting?()
    return selection
  }

  func present(_ message: AppMessage) async -> Bool {
    messages.append(message)
    return acceptsMessages
  }
}
