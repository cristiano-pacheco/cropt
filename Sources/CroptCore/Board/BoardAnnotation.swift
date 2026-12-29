import CoreGraphics

/// An Annotation on the Board, and what it belongs to.
struct BoardAnnotation: Sendable {
  /// What an Annotation follows when the user moves, resizes or deletes something.
  enum Owner: Hashable, Sendable {
    /// Its positions are in pixels of that image, as in the Editor.
    case image(BoardImage.ID)
    /// In pixels of that image too. It also reaches over others or beside it, so it lies above all
    /// images. A Filled Rectangle also stays on the image itself, for when something covers that.
    case over(BoardImage.ID)
    /// A line from one image to another. Each end is in pixels of its own image and follows that
    /// one. Everything else is in the measures of `BoardSurface`.
    case link(BoardImage.ID, BoardImage.ID)
    /// The Board itself. It is in the measures of `BoardSurface` and stays where it is.
    case board

    /// Whether it lies on one image only.
    var isOnImage: Bool { if case .image = self { true } else { false } }

    /// The images it follows.
    var images: [BoardImage.ID] {
      switch self {
      case .image(let id), .over(let id): [id]
      case .link(let start, let end): [start, end]
      case .board: []
      }
    }
  }

  /// In the measures of its owner.
  var annotation: any Annotation
  var owner: Owner
  /// Whether it lies in a part of its image that the crop took away. It waits there, unseen, and
  /// returns with a wider crop.
  var isCut = false
  /// The Annotation that the user still draws, if this is another part of it.
  var partOf: AnnotationID?
  /// Whether it shows nothing outside its image.
  var isClipped: Bool { owner.isOnImage && annotation.staysInImage }

  func isSame(as other: Self) -> Bool {
    owner == other.owner && isCut == other.isCut && annotation.isEqual(to: other.annotation)
  }
}

/// The surface that the tools draw on. All Annotations of the Board are on it together, whatever
/// they belong to.
///
/// It has 2 pixels for each point of the Board. The Board has no edges, but a surface does, so it
/// begins far away to the left and above.
enum BoardSurface {
  static let pixelsPerPoint: CGFloat = 2
  private static let start: CGFloat = 50_000
  static let size = CGSize(width: 200_000, height: 200_000)

  /// Where a place on the Board is on the surface.
  static let fromBoard = CGAffineTransform(
    a: pixelsPerPoint, b: 0, c: 0, d: pixelsPerPoint, tx: start * pixelsPerPoint,
    ty: start * pixelsPerPoint)
  /// Where a place on the surface is on the Board.
  static let toBoard = fromBoard.inverted()
  /// Draws what belongs to no image. It has no pixels of its own.
  static let renderer = EditorRenderer(
    ImageLevels(blank: size), pixelsPerPoint: pixelsPerPoint, key: RedactionKey())

  /// From the pixels of an image, of which `crop` is seen at `frame` on the Board, to the surface.
  static func fromImage(_ crop: CGRect, at frame: CGRect) -> CGAffineTransform {
    let target = frame.applying(fromBoard)
    let scale = target.width / crop.width
    return CGAffineTransform(
      a: scale, b: 0, c: 0, d: scale, tx: target.minX - crop.minX * scale,
      ty: target.minY - crop.minY * scale)
  }
}

extension Annotation {
  /// The same at another place and size. `transform` neither turns nor stretches.
  func placed(by transform: CGAffineTransform) -> any Annotation {
    var new = self
    let old = style.thickness
    let thickness = old * transform.a
    let whole = thickness.rounded()
    // A size that the user chose stays exactly that, so the bar still knows its name.
    new.style.thickness = abs(thickness - whole) < 0.01 ? whole : thickness
    new.style.leastOutline = style.leastOutline.map { $0 * transform.a }
    if var scaled = new as? any ScaledFromCorners {
      scaled.sizeChanged(from: old)
      scaled.anchors = anchors.map { $0.applying(transform) }
      return scaled
    }
    new.anchors = anchors.map { $0.applying(transform) }
    return new
  }

  /// Whether both are at the same place, although they may look different or say something else. The
  /// way to an owner and back can be off by a rounding error.
  func isPlaced(as other: any Annotation) -> Bool {
    anchors.count == other.anchors.count
      && zip(anchors, other.anchors).allSatisfy {
        abs($0.x - $1.x) < 0.001 && abs($0.y - $1.y) < 0.001
      }
  }

  /// What the user sees as its place, without a shadow.
  var area: CGRect { (self as? any BoxShaped)?.box ?? selectionFrame ?? bounds }
}
