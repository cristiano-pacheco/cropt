import CoreGraphics

extension BoardScene {
  /// One Annotation above all images.
  public struct Overlay: Identifiable, Sendable {
    let content: BoardAnnotation
    /// Its number on the Board, for a Counter.
    let number: Int?
    /// Where a later Redaction or Filled Rectangle on an image hides it.
    let hidden: [BoardContent.Covering]

    /// Tells it from the others.
    public var id: AnnotationID { content.annotation.id }
    /// What VoiceOver calls it.
    public var spokenName: String { content.annotation.spokenName }
    /// The images it follows: both for a line between two, and none when it belongs to the Board.
    public var images: [BoardImage.ID] { content.owner.images }
  }

  /// An `Overlay` at a place on the Board, ready to be drawn.
  public struct PlacedOverlay: Sendable {
    let annotation: any Annotation
    let number: Int?
    /// Where nothing of it may show, in its own measures.
    let holes: [CGRect]
    /// The only place where it shows, if it lies on one image.
    let clip: CGRect?
    /// The way from the measures of `annotation` to the Board.
    public let toBoard: CGAffineTransform

    /// What the user sees as its place, on the Board.
    public var frame: CGRect { annotation.area.applying(toBoard) }
    /// Whether it mixes with what is beneath it, as a Highlighter does.
    public var isTint: Bool { annotation.staysInImage && !annotation.hidesBeneath }

    /// Whether both have the same pictures, at whatever place of the Board.
    public func hasSamePictures(as other: Self) -> Bool {
      annotation.isEqual(to: other.annotation) && number == other.number && clip == other.clip
        && holes.count == other.holes.count
        && zip(holes, other.holes).allSatisfy { $0.isAlmost($1) }
    }

    /// Draws it on what is there already. `context` has the units of `annotation`.
    ///
    /// A pixel at an edge must not mix what is hidden with what hides it. So an area that hides, or
    /// is hidden, always has whole pixels of `context`.
    func draw(in context: CGContext) {
      if let clip { context.clip(to: clip) }
      for hole in holes {
        let all = context.boundingBoxOfClipPath
        context.addRect(all.insetBy(dx: -1, dy: -1))
        context.addRect(context.onWholePixels(hole))
        context.clip(using: .evenOdd)
      }
      var annotation = annotation
      if annotation.hidesBeneath, var box = annotation as? any BoxShaped {
        box.box = context.onWholePixels(box.box)
        annotation = box
      }
      BoardSurface.renderer.drawAlone(
        annotation, numbers: number.map { [annotation.id: $0] } ?? [:], in: context)
    }

    /// What it looks like, for layers above the images, with about `scale` pixels for each of its
    /// units. `nil` when there is no memory for it.
    public func pictures(scale: CGFloat) -> Pictures? {
      let area = annotation.bounds.integral
      func picture(on ground: CGColor?) -> CGImage? {
        BoardSurface.renderer.picture(showing: area, scale: scale, on: ground, draw: draw)
      }
      guard isTint else {
        return picture(on: nil).map { Pictures(area: area, normal: $0) }
      }
      // It makes light places darker and dark places lighter. What it does to white and to black is
      // all that a layer needs to do the same to everything between.
      guard let darker = picture(on: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)),
        let lighter = picture(on: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
      else { return nil }
      return Pictures(area: area, multiplied: darker, lightened: lighter)
    }
  }

  /// The pictures of one `Overlay`, one for each way to mix it with what is beneath.
  public struct Pictures: Sendable {
    /// What they cover, in the measures of the Annotation.
    public let area: CGRect
    /// Covers what is beneath.
    public private(set) var normal: CGImage?
    /// To multiply with what is beneath.
    public private(set) var multiplied: CGImage?
    /// To put on that where it is lighter.
    public private(set) var lightened: CGImage?
  }

  /// Where `overlay` is. `frames` are the images that are seen somewhere else than in the scene.
  public func place(
    _ overlay: Overlay, seenAt frames: [BoardImage.ID: CGRect] = [:]
  ) -> PlacedOverlay {
    let (annotation, toBoard) = overlay.content.asDrawn { id in
      pictures.first { $0.id == id }.map {
        BoardSurface.fromImage($0.image.content.crop, at: frames[id] ?? $0.frame)
      }
    }
    let back = toBoard.inverted()
    let holes = overlay.hidden.compactMap { covering in
      pictures.first { $0.id == covering.image }.map {
        BoardImage.frame(
          of: covering.area, whenSeeing: $0.image.content.crop,
          at: frames[covering.image] ?? $0.frame
        ).applying(back)
      }
    }
    var clip: CGRect?
    if overlay.content.isClipped, let id = overlay.images.first {
      clip = pictures.first { $0.id == id }?.image.content.crop
    }
    return PlacedOverlay(
      annotation: annotation, number: overlay.number, holes: holes, clip: clip, toBoard: toBoard)
  }
}

extension CGContext {
  /// The smallest area of whole pixels around `area`, which is in the units of this context.
  fileprivate func onWholePixels(_ area: CGRect) -> CGRect {
    convertToUserSpace(convertToDeviceSpace(area).onWholePixels)
  }
}

extension CGRect {
  /// Whether both are the same but for a rounding error.
  public func isAlmost(_ other: CGRect) -> Bool {
    let most = 0.001
    return abs(minX - other.minX) < most && abs(minY - other.minY) < most
      && abs(width - other.width) < most && abs(height - other.height) < most
  }
}

extension BoardScene.Overlay: Equatable {
  /// Whether both look the same, on images at the same places.
  public static func == (one: Self, other: Self) -> Bool {
    one.content.isSame(as: other.content) && one.number == other.number
      && one.hidden == other.hidden
  }
}
