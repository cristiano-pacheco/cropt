import CoreGraphics

/// Creates, changes and closes Pins.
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
  func pin(_ export: Export?, sizeOnScreen: CGSize, on display: Display) async -> Bool {
    guard let export, let image = await export.imageForPin() else {
      _ = await messages.present(.pinFailed)
      return false
    }
    let id = Pin.ID(number: nextNumber)
    nextNumber += 1
    pins.append(
      Pin(
        id: id, shown: (export.id, export.info.id), image: image, sizeOnScreen: sizeOnScreen,
        display: display))
    presenter.show(pins)
    return true
  }

  /// The Captures in a Pin that quitting would lose.
  var unkeptCaptures: Set<CaptureInfo.ID> {
    Set(pins.map(\.shown).filter { !kept.contains($0.image) }.map(\.capture))
  }

  func perform(_ action: PinAction, on id: Pin.ID) {
    guard let index = pins.firstIndex(where: { $0.id == id }) else { return }
    switch action {
    case .setOpacity(let opacity):
      pins[index].opacity = opacity
    case .close:
      pins.remove(at: index)
    }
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
