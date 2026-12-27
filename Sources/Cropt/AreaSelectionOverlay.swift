import AppKit
import CroptCore

/// Puts a selection view over every display and waits for the user.
@MainActor
final class AreaSelectionOverlay: AreaSelecting {
  private let panels = SelectionPanels<AreaSelection>()

  func selectArea(with aids: SelectionAids) async -> AreaSelection? {
    var views: [AreaSelectionView] = []
    var frozenImageViews: [FrozenImageView] = []
    let selection = await panels.choose(with: .crosshair) { panel, screen in
      guard let display = Display(screen) else { return false }
      let view = AreaSelectionView(display: display, aids: aids) { [panels] in panels.finish($0) }
      let frozenImageView = aids.frozenImage(of: display).map {
        FrozenImageView($0, size: display.size)
      }
      panel.show(view, over: frozenImageView)
      // Before the pointer moves for the first time.
      let pointer = NSEvent.mouseLocation
      if NSMouseInRect(pointer, panel.frame, false) {
        view.movePointer(to: view.convert(panel.convertPoint(fromScreen: pointer), from: nil))
      }
      views.append(view)
      if let frozenImageView { frozenImageViews.append(frozenImageView) }
      return true
    }
    // Lets go of every image of the screen, also when the user cancelled.
    for view in views { view.close() }
    for view in frozenImageViews { view.close() }
    return selection
  }
}

extension Display {
  /// Describes a macOS screen, or returns `nil` when macOS does not say which display it is.
  init?(_ screen: NSScreen) {
    guard let id = screen.displayID else { return nil }
    self.init(id: id, size: screen.frame.size, scale: screen.backingScaleFactor)
  }
}
