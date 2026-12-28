import AppKit

@testable import CroptApp
@testable import CroptCore

/// Settings in memory.
@MainActor
final class TestSettings: SettingsStoring {
  private var values: [String: Data] = [:]

  func data(for name: String) -> Data? { values[name] }
  func set(_ data: Data, for name: String) { values[name] = data }

  /// Changes a setting as if the user had done it the last time Cropt ran. Do it before Cropt
  /// reads it.
  func set<Value>(_ key: SettingKey<Value>, to value: Value) throws {
    values[key.name] = try JSONEncoder().encode(value)
  }
}

/// The keys Cropt listens for while any app is in front.
@MainActor
final class TestHotKeys: HotKeyListening {
  private var listening: [HotKeyID: (keys: KeyCombination, pressed: () -> Void)] = [:]
  private var nextNumber: UInt32 = 1

  func listen(for keys: KeyCombination, pressed: @escaping () -> Void) -> HotKeyID? {
    let id = HotKeyID(number: nextNumber)
    nextNumber += 1
    listening[id] = (keys, pressed)
    return id
  }

  func stopListening(_ id: HotKeyID) { listening[id] = nil }

  /// Presses `keys` in whatever app is in front. Returns whether Cropt listens for them.
  func press(_ keys: KeyCombination) -> Bool {
    let pressed = listening.values.filter { $0.keys == keys }
    for key in pressed { key.pressed() }
    return !pressed.isEmpty
  }
}

/// The menu bar. It holds the real menu, but no icon that the person at this Mac would see.
@MainActor
final class TestMenuBar: MenuBarPlacing {
  /// The menu of the Cropt icon, or `nil` without the icon.
  private(set) var menu: NSMenu?

  func add(_ menu: NSMenu) { self.menu = menu }
  func remove() { menu = nil }

  /// The titles in the menu, as if the user opened it now.
  var titles: [String] {
    guard let menu else { return [] }
    menu.delegate?.menuNeedsUpdate?(menu)
    return menu.items.map(\.title)
  }
}

@MainActor
final class TestSounds: SoundPlaying {
  private(set) var captures = 0
  func playCaptureSound() { captures += 1 }
}

@MainActor
final class TestLoginItem: LoginItemControlling {
  private(set) var state = LoginItemState.off
  func register() throws { state = .on }
  func unregister() throws { state = .off }
  func openSystemSettings() {}
}
