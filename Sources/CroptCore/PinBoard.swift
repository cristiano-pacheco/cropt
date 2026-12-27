import CoreGraphics
import ImageIO

/// Creates, changes and closes Pins.
@MainActor
final class PinBoard {
  private let presenter: any PinPresenting
  private let messages: any MessagePresenting
  /// The Pins on screen, oldest first.
  private var pins: [Pin] = []
  private var nextNumber = 1

  /// The largest image of a Pin, in pixels. No display shows more, and an endless Scrolling Capture
  /// would otherwise fill the memory.
  private static let imageLimit = CGSize(width: 8192, height: 8192)

  init(presenter: any PinPresenting, messages: any MessagePresenting) {
    self.presenter = presenter
    self.messages = messages
  }

  /// Pins an image on `display`. It needs no Thumbnail.
  func pin(_ export: Export, sizeOnScreen: CGSize, on display: Display) async {
    guard let image = await export.image(fitting: Self.imageLimit) else {
      _ = await messages.present(.pinFailed)
      return
    }
    let id = Pin.ID(number: nextNumber)
    nextNumber += 1
    pins.append(Pin(id: id, image: image, sizeOnScreen: sizeOnScreen, display: display))
    presenter.show(pins)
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

extension AppMessage {
  static let pinFailed = AppMessage(
    title: "Cropt could not pin the capture",
    text: "Your Mac may be low on memory. Close some windows and try again.",
    actionTitle: nil)
}

extension Export {
  /// Draws the image with its own colours in at most `limit` pixels, away from the main thread.
  @concurrent
  fileprivate func image(fitting limit: CGSize) async -> CGImage? {
    guard let png = data(as: .png),
      let source = CGImageSourceCreateWithData(png as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    // Drawn even at full size: the image from the PNG would only be decoded on the main thread,
    // when it first appears.
    return image.redrawn(fitting: limit, in: image.colorSpace?.name ?? CGColorSpace.displayP3)
  }
}
