import CoreGraphics

/// Creates, changes and closes Pins. `QuickAccess` does what also concerns their Captures.
@MainActor
final class PinBoard {
  private let presenter: any PinPresenting
  private let messages: any MessagePresenting
  /// The Pins on screen, oldest first.
  private var pins: [Pin] = []
  private var nextNumber = 1
  private let kept: KeptImages

  init(presenter: any PinPresenting, messages: any MessagePresenting, kept: KeptImages) {
    self.kept = kept
    self.presenter = presenter
    self.messages = messages
  }

  /// Pins an image on `display`, and tells the user when it cannot or when there is none. Returns
  /// whether it worked. It needs no Thumbnail.
  func pin(
    _ export: Export?, of thumbnail: Thumbnail.ID, sizeOnScreen: CGSize, on display: Display
  ) async -> Bool {
    guard let export, let image = await export.imageForPin() else {
      _ = await messages.present(.pinFailed)
      return false
    }
    let id = Pin.ID(number: nextNumber)
    nextNumber += 1
    pins.append(
      Pin(
        id: id, thumbnail: thumbnail, export: export, image: image, sizeOnScreen: sizeOnScreen,
        display: display))
    presenter.show(pins)
    return true
  }

  /// The Captures in a Pin that quitting would lose.
  var unkeptCaptures: Set<CaptureInfo.ID> {
    Set(pins.map(\.export).filter { !kept.contains($0.id) }.map(\.info.id))
  }

  /// The Pin, unless it is closed.
  func pin(_ id: Pin.ID) -> Pin? { pins.first { $0.id == id } }

  /// Every Pin, oldest first.
  var ids: [Pin.ID] { pins.map(\.id) }

  func hasPin(of thumbnail: Thumbnail.ID) -> Bool { pins.contains { $0.thumbnail == thumbnail } }

  func setOpacity(of id: Pin.ID, to opacity: PinOpacity) { update(id) { $0.opacity = opacity } }

  func confirm(_ action: PinAction?, on id: Pin.ID) { update(id) { $0.confirmed = action } }

  func close(_ ids: Set<Pin.ID>) {
    pins.removeAll { ids.contains($0.id) }
    presenter.show(pins)
  }

  private func update(_ id: Pin.ID, _ change: (inout Pin) -> Void) {
    guard let index = pins.firstIndex(where: { $0.id == id }) else { return }
    change(&pins[index])
    presenter.show(pins)
  }
}

extension Export {
  /// Draws the image with its own colours, away from the main thread.
  ///
  /// It keeps every pixel, because the user can enlarge a Pin. The limit of a Scrolling Capture
  /// also limits its memory.
  @concurrent
  fileprivate func imageForPin() async -> CGImage? {
    guard let image = image() else { return nil }
    // The image from the PNG would only be decoded on the main thread, when it first appears.
    return image.redrawn(
      width: image.width, height: image.height,
      in: image.colorSpace?.name ?? CGColorSpace.displayP3)
  }
}
