import AppKit

@testable import CroptApp
import CroptCore

extension Scenario {
  /// Cropt spends most of the day in the menu bar, where it should need next to nothing.
  /// docs/technical-checks.md has the numbers.
  static let memory = [
    Scenario("No selection draws a picture as large as the display") { user in
      user.mac.screen.windows = [
        ScreenWindow(
          id: 7, frame: CGRect(x: 300, y: 200, width: 500, height: 320), layer: 0, opacity: 1,
          isCropt: false)
      ]
      for item in ["Capture Area", "Capture Window"] {
        try await user.chooseFromMenuBar(item)
        let panel = try await user.selectionPanel()
        let large = panel.allViews.filter { $0.bounds.size == panel.frame.size }
        try check(large.contains { $0.acceptsFirstResponder }, "\(item) covers the display")
        // The plain view that holds the others draws nothing.
        for view in large where type(of: view) != NSView.self {
          try check(view.wantsUpdateLayer, "\(item): \(type(of: view)) uses layers")
        }
        await user.press(.escape)
      }
    },

    Scenario("A closed Editor and a closed Board leave no window in memory") { user in
      user.capturesToLose = 1
      _ = try await user.captureArea()
      weak var editor: NSWindow?
      weak var board: NSWindow?
      do {
        let page = try await user.edit()
        editor = page.window
        try await user.click("Done", in: page)
      }
      do {
        let window = try await user.openBoard()
        board = window
        await user.pressCommand("w")
      }
      // The next window takes the place of what AppKit still remembers of the last one.
      try await user.chooseFromMenuBar("Settings…")
      await user.pressCommand("w")
      try await user.wait(for: "both windows to leave the memory") {
        editor == nil && board == nil
      }
    },

    Scenario("Cropt starts again by itself, but never while the user has something open") { user in
      _ = try await user.captureArea()
      try await user.letTimePass(.seconds(900))
      try check(user.mac.freshStarts, is: 0, "the starts with a Thumbnail on screen")
      try await user.click("Close", in: user.thumbnail())
      try await user.chooseFromMenuBar("Settings…")
      try await user.letTimePass(.seconds(3900))
      try check(user.mac.freshStarts, is: 0, "the starts with the settings open")
      await user.pressCommand("w")
      try await user.letTimePass(.seconds(250))
      try check(user.mac.freshStarts, is: 0, "the starts right after the last use")
      // On a busy Mac, macOS says late that the window left, and the five minutes start then.
      try await user.letTimePass(.seconds(301))
      try check(user.mac.freshStarts, is: 1, "the starts after five minutes")
    },
  ]
}
