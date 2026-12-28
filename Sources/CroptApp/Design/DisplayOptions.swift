import AppKit
import SwiftUI

/// What the user asked of every app in System Settings, Accessibility, Display. Everything in Cropt
/// that depends on it reads it here.
struct DisplayOptions: Equatable {
  /// Edges have to be easy to see.
  var increasesContrast = false
  /// Nothing may move or grow.
  var reducesMotion = false

  /// As they are now.
  @MainActor
  static var current: Self {
    let workspace = NSWorkspace.shared
    return Self(
      increasesContrast: workspace.accessibilityDisplayShouldIncreaseContrast,
      reducesMotion: workspace.accessibilityDisplayShouldReduceMotion)
  }
}

extension EnvironmentValues {
  var displayOptions: DisplayOptions {
    get { self[DisplayOptionsKey.self] }
    set { self[DisplayOptionsKey.self] = newValue }
  }
}

private struct DisplayOptionsKey: EnvironmentKey {
  static let defaultValue = DisplayOptions()
}

extension View {
  /// Gives the views inside the `displayOptions` of this Mac. Put it around everything that a
  /// window shows.
  func followingDisplayOptions() -> some View { modifier(FollowDisplayOptions()) }
}

private struct FollowDisplayOptions: ViewModifier {
  @State private var options = DisplayOptions.current

  func body(content: Content) -> some View {
    content
      .environment(\.displayOptions, options)
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
      ) { _ in options = .current }
  }
}
